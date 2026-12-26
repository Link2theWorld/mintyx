import Foundation
import NetworkExtension

/// Starts and stops the packet tunnel, newest request first, and reports what
/// really runs: a start that never connects fails, a tunnel someone else ends
/// stops the run, and one connected from Settings joins it.
///
/// With the kill switch on, iOS lets traffic out through the tunnel only and,
/// once a run has connected, brings a lost tunnel back on demand. Such a run
/// goes on, blocked, until [stop] lifts the hold.
final class TunnelController {
    enum Guard: String {
        case off, protected, blocked
    }

    enum Failure: String {
        case vpnPermission = "vpn_permission"
        case service
    }

    private enum Phase {
        case idle, preparing, connecting
    }

    var onConnected: ((NETunnelProviderSession) -> Void)?
    var onDisconnected: (() -> Void)?
    var onStopped: ((Failure?) -> Void)?

    private(set) var isRunRequested = false
    private var manager: NETunnelProviderManager?
    private var observers: [NSObjectProtocol] = []
    private var waiting: [() -> Void]? = []
    private var phase = Phase.idle
    private var attempt = 0
    private var connected = false
    private var stopRequested = false
    private var restart = false

    private var providerBundleIdentifier: String {
        (Bundle.main.bundleIdentifier ?? "") + ".PacketTunnel"
    }

    init() {
        NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
            DispatchQueue.main.async {
                if let error {
                    NSLog("Myntra: unable to load the VPN configuration: \(error)")
                }
                self?.loaded(managers ?? [])
            }
        }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    var session: NETunnelProviderSession? {
        connected ? manager?.connection as? NETunnelProviderSession : nil
    }

    /// A held run counts as running before its tunnel is back.
    var runTime: Int {
        guard isRunRequested, connected || isHeld else {
            return 0
        }
        let date = connected ? manager?.connection.connectedDate : nil
        return Int((date ?? Date()).timeIntervalSince1970 * 1000)
    }

    var guardState: Guard {
        guard isRunRequested else {
            return .off
        }
        if connected {
            return manager?.protocolConfiguration?.includeAllNetworks == true ? .protected : .off
        }
        return isHeld ? .blocked : .off
    }

    /// iOS starts the tunnel by itself and keeps traffic back until it is up.
    private var isHeld: Bool {
        manager?.isOnDemandEnabled == true && manager?.protocolConfiguration?.includeAllNetworks == true
    }

    func whenLoaded(_ action: @escaping () -> Void) {
        if waiting == nil {
            action()
        } else {
            waiting?.append(action)
        }
    }

    func start() {
        isRunRequested = true
        whenLoaded { [self] in
            guard isRunRequested, phase == .idle else {
                return
            }
            if stopRequested {
                restart = true
                return
            }
            guard !connected else {
                return
            }
            attempt += 1
            let current = attempt
            phase = .preparing
            prepare { [self] error in
                guard current == attempt, phase == .preparing else {
                    return
                }
                phase = .idle
                guard isRunRequested else {
                    return
                }
                if let error {
                    fail(.vpnPermission, error)
                    return
                }
                do {
                    try manager?.connection.startVPNTunnel(
                        options: isHeld ? nil : [TunnelStart.reportsFailure: true as NSNumber]
                    )
                    phase = .connecting
                } catch {
                    fail(.service, error)
                }
            }
        }
    }

    func stop() {
        isRunRequested = false
        restart = false
        whenLoaded { [self] in
            guard !isRunRequested else {
                return
            }
            phase = .idle
            guard let manager, manager.isOnDemandEnabled || Self.isUp(manager.connection) else {
                return
            }
            stopRequested = true
            // On demand, iOS would start the tunnel again at once.
            setOnDemand(false) { [self] in
                guard Self.isUp(manager.connection) else {
                    disconnected()
                    return
                }
                manager.connection.stopVPNTunnel()
            }
        }
    }

    private static func isUp(_ connection: NEVPNConnection) -> Bool {
        connection.status != .disconnected && connection.status != .invalid
    }

    private func fail(_ failure: Failure, _ error: Error) {
        NSLog("Myntra: unable to start the VPN: \(error)")
        guard !isHeld else {
            return
        }
        isRunRequested = false
        onStopped?(failure)
    }

    /// Loads first, as a save over a change made in Settings is refused.
    private func setOnDemand(_ enabled: Bool, _ done: @escaping () -> Void = {}) {
        guard let manager, manager.isOnDemandEnabled != enabled else {
            done()
            return
        }
        manager.loadFromPreferences { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, !enabled || self.connected && self.isRunRequested else {
                    done()
                    return
                }
                let rule = NEOnDemandRuleConnect()
                rule.interfaceTypeMatch = .any
                manager.onDemandRules = [rule]
                manager.isOnDemandEnabled = enabled
                manager.saveToPreferences { error in
                    if let error {
                        NSLog("Myntra: unable to set the VPN's on-demand state: \(error)")
                    }
                    DispatchQueue.main.async(execute: done)
                }
            }
        }
    }

    private func loaded(_ managers: [NETunnelProviderManager]) {
        let manager = managers.first {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                == providerBundleIdentifier
        }
        if let manager {
            adopt(manager)
            if manager.connection.status == .connected {
                connected = true
                isRunRequested = true
                hold()
            } else if isHeld {
                isRunRequested = true
            }
        }
        let actions = waiting ?? []
        waiting = nil
        actions.forEach { $0() }
    }

    private func adopt(_ manager: NETunnelProviderManager) {
        let center = NotificationCenter.default
        observers.forEach(center.removeObserver)
        self.manager = manager
        observers = [
            center.addObserver(forName: .NEVPNStatusDidChange, object: manager.connection, queue: .main) { [weak self] _ in
                self?.statusChanged()
            },
            center.addObserver(forName: .NEVPNConfigurationChange, object: manager, queue: .main) { [weak self] _ in
                self?.configurationChanged()
            },
        ]
    }

    /// iOS waits for an app to want the network, and lets its first packets out
    /// before the hold is back. Loads first, as Settings may have lifted it.
    private func resume() {
        manager?.loadFromPreferences { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, let connection = self.manager?.connection, self.phase == .idle,
                      self.isRunRequested, self.isHeld, !Self.isUp(connection)
                else {
                    return
                }
                try? connection.startVPNTunnel()
            }
        }
    }

    /// Settings can lift the hold too, which this copy only learns by loading.
    private func configurationChanged() {
        manager?.loadFromPreferences { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, let manager = self.manager, self.phase == .idle, !self.stopRequested,
                      self.isRunRequested, !self.isHeld, !Self.isUp(manager.connection)
                else {
                    return
                }
                self.disconnected()
            }
        }
    }

    private func prepare(_ done: @escaping (Error?) -> Void) {
        let manager = self.manager ?? NETunnelProviderManager()
        let killSwitch = (try? TunnelState.load())?.vpnOptions.killSwitch ?? false
        let configuration = manager.protocolConfiguration as? NETunnelProviderProtocol ?? NETunnelProviderProtocol()
        configuration.providerBundleIdentifier = providerBundleIdentifier
        configuration.serverAddress = "Myntra"
        configuration.includeAllNetworks = killSwitch
        configuration.excludeLocalNetworks = true
        manager.protocolConfiguration = configuration
        manager.localizedDescription = "Myntra"
        manager.isEnabled = true
        if !killSwitch {
            manager.isOnDemandEnabled = false
        }
        manager.saveToPreferences { error in
            if let error {
                DispatchQueue.main.async { done(error) }
                return
            }
            manager.loadFromPreferences { error in
                DispatchQueue.main.async { [self] in
                    if error == nil, self.manager !== manager {
                        adopt(manager)
                    }
                    done(error)
                }
            }
        }
    }

    private func statusChanged() {
        guard let connection = manager?.connection else {
            return
        }
        switch connection.status {
        case .connected:
            phase = .idle
            guard !connected else {
                return
            }
            if !isRunRequested {
                if stopRequested {
                    connection.stopVPNTunnel()
                    return
                }
                isRunRequested = true
            }
            connected = true
            hold()
            if let session = connection as? NETunnelProviderSession {
                onConnected?(session)
            }
        case .disconnected, .invalid:
            disconnected()
        default:
            break
        }
    }

    /// Only once connected, so a start that fails never leaves the phone offline.
    private func hold() {
        if manager?.protocolConfiguration?.includeAllNetworks == true {
            setOnDemand(true)
        }
    }

    private func disconnected() {
        let failed = phase == .connecting
        let wasConnected = connected
        let lost = isRunRequested && isHeld
        connected = false
        stopRequested = false
        phase = .idle
        if lost {
            if wasConnected {
                onDisconnected?()
            }
            resume()
            return
        }
        if restart {
            restart = false
            if wasConnected {
                onDisconnected?()
            }
            start()
            return
        }
        if isRunRequested {
            isRunRequested = false
            onStopped?(failed ? .service : nil)
        }
        if wasConnected {
            onDisconnected?()
        }
    }
}
