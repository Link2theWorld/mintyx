import Foundation
import Mobile
import Network
import NetworkExtension

/// Runs the Core in the tunnel's own process, on the profile and VPN options
/// the app last saved to the App Group, and answers the app's Core calls.
final class PacketTunnelProvider: NEPacketTunnelProvider {
    /// iOS ends a packet tunnel past about 50 MiB; the Go heap gets less so its GC runs first.
    private static let memoryLimit: Int64 = 36 << 20
    private static let retryDelay: TimeInterval = 3

    private let events = EventQueue()
    private let starts = DispatchQueue(label: "PacketTunnel.start")
    private var isStopped = false
    private var pathMonitor: NWPathMonitor?

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        MobileLimitMemory(Self.memoryLimit)
        starts.sync { isStopped = false }
        let retries = protocolConfiguration.includeAllNetworks && options?[TunnelStart.reportsFailure] == nil
        start(retries: retries, completionHandler)
    }

    /// Told of a failed start, iOS lets traffic past the kill switch until it
    /// starts the tunnel again, so such a start goes on trying instead.
    private func start(retries: Bool, _ completionHandler: @escaping (Error?) -> Void) {
        startCore { [weak self] error in
            guard let self, let error, retries else {
                completionHandler(error)
                return
            }
            NSLog("Myntra: unable to start the tunnel, trying again: \(error)")
            self.starts.asyncAfter(deadline: .now() + Self.retryDelay) { [weak self] in
                guard let self, !self.isStopped else {
                    return
                }
                self.start(retries: true, completionHandler)
            }
        }
    }

    private func startCore(_ completionHandler: @escaping (Error?) -> Void) {
        let state: TunnelState
        let initParams: String
        do {
            state = try TunnelState.load()
            let params: [String: Any] = [
                "home-dir": try AppGroup.homeDirectory().path,
                "version": ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
            ]
            initParams = String(decoding: try JSONSerialization.data(withJSONObject: params), as: UTF8.self)
        } catch {
            completionHandler(error)
            return
        }
        MobileQuickSetup(initParams, state.setupParams, ResultHandler { [weak self] answer in
            let message = String(decoding: answer, as: UTF8.self)
            guard message.isEmpty else {
                completionHandler(PacketTunnelError.core(message))
                return
            }
            self?.applyLiveSettings(state.updateParams) {
                self?.connect(TunnelSettings(options: state.vpnOptions), completionHandler)
            }
        })
    }

    /// The profile on disk holds the mixed port, mode and the like as of its
    /// last full setup; the app changes them since in its Core's memory only.
    private func applyLiveSettings(_ params: String?, then next: @escaping () -> Void) {
        guard let params else {
            next()
            return
        }
        MobileInvokeMethod(#"{"method":"config.update","arguments":"# + params + "}", ResultHandler { _ in next() })
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        starts.sync { isStopped = true }
        pathMonitor?.cancel()
        pathMonitor = nil
        events.detach()
        MobileStopTun()
        completionHandler()
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        guard let (message, payload) = TunnelMessage.decode(messageData) else {
            completionHandler?(nil)
            return
        }
        switch message {
        case .invoke:
            MobileInvokeMethod(String(decoding: payload, as: UTF8.self), ResultHandler { completionHandler?($0) })
        case .events:
            events.take { completionHandler?($0) }
        case .detach:
            events.detach()
            completionHandler?(nil)
        }
    }

    private func connect(_ settings: TunnelSettings, _ completionHandler: @escaping (Error?) -> Void) {
        let stack = usableStack(settings.options.stack)
        setTunnelNetworkSettings(settings.network()) { [weak self] error in
            if let error {
                completionHandler(error)
                return
            }
            let fd = MobileTunnelFileDescriptor()
            guard fd >= 0,
                  MobileStartTun(fd, stack, settings.address, settings.coreDns, settings.coreOptions)
            else {
                completionHandler(PacketTunnelError.tun)
                return
            }
            self?.watchNetwork()
            completionHandler(nil)
        }
    }

    /// The system stack takes connections on the tunnel's own interface, which
    /// iOS no longer delivers to it under the kill switch.
    private func usableStack(_ chosen: String) -> String {
        let usesSystem = ["system", "mixed"].contains(chosen)
        return protocolConfiguration.includeAllNetworks && usesSystem ? "gvisor" : chosen
    }

    private func watchNetwork() {
        let monitor = NWPathMonitor()
        var current: Network.NWPath?
        monitor.pathUpdateHandler = { path in
            defer { current = path }
            guard let previous = current, path.status == .satisfied, path != previous else {
                return
            }
            MobileResetNetwork()
        }
        monitor.start(queue: DispatchQueue(label: "PacketTunnel.network"))
        pathMonitor = monitor
    }
}

enum PacketTunnelError: LocalizedError {
    case core(String)
    case tun

    var errorDescription: String? {
        switch self {
        case let .core(message):
            return message
        case .tun:
            return "The Core did not take the tunnel's interface"
        }
    }
}
