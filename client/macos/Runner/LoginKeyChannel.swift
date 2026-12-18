import CryptoKit
import FlutterMacOS
import Foundation
import LocalAuthentication

/// Login keys for Mintyx panels. Dart keeps each private key in the keychain: a software key
/// as its raw Ed25519 bytes, a hardware key as the blob only this Mac's Secure Enclave can use,
/// which asks for Touch ID or the login password every time it signs.
enum LoginKeyChannel {
    static func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(
            name: "com.follow.clash/login_key",
            binaryMessenger: messenger
        )
        channel.setMethodCallHandler(handle)
    }

    private static func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "hardwareAvailable":
            result(SecureEnclave.isAvailable)
        case "create":
            run(result) { try create(hardware: args["hardware"] as? Bool ?? false) }
        case "sign":
            guard let privateKey = (args["privateKey"] as? String).flatMap({ Data(base64Encoded: $0) }),
                  let message = args["message"] as? String
            else {
                result(FlutterError(code: "invalid", message: "missing key or message", details: nil))
                return
            }
            let hardware = args["hardware"] as? Bool ?? false
            let reason = args["reason"] as? String ?? ""
            run(result) {
                try sign(hardware: hardware, privateKey: privateKey, message: Data(message.utf8), reason: reason)
            }
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    /// A hardware key waits for its owner, so the work leaves the main thread.
    private static func run(_ result: @escaping FlutterResult, _ work: @escaping () throws -> Any) {
        DispatchQueue.global(qos: .userInitiated).async {
            let reply: Any
            do {
                reply = try work()
            } catch {
                reply = flutterError(error)
            }
            DispatchQueue.main.async { result(reply) }
        }
    }

    private static func create(hardware: Bool) throws -> [String: String] {
        if !hardware {
            let key = Curve25519.Signing.PrivateKey()
            return [
                "publicKey": key.publicKey.rawRepresentation.base64EncodedString(),
                "privateKey": key.rawRepresentation.base64EncodedString(),
            ]
        }
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            [.privateKeyUsage, .userPresence],
            &error
        ) else {
            throw error!.takeRetainedValue() as Error
        }
        let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: access)
        return [
            "publicKey": key.publicKey.x963Representation.base64EncodedString(),
            "privateKey": key.dataRepresentation.base64EncodedString(),
        ]
    }

    private static func sign(hardware: Bool, privateKey: Data, message: Data, reason: String) throws -> String {
        if !hardware {
            let key = try Curve25519.Signing.PrivateKey(rawRepresentation: privateKey)
            return try key.signature(for: message).base64EncodedString()
        }
        let context = LAContext()
        if !reason.isEmpty {
            context.localizedReason = reason
        }
        let key = try SecureEnclave.P256.Signing.PrivateKey(
            dataRepresentation: privateKey,
            authenticationContext: context
        )
        return try key.signature(for: message).derRepresentation.base64EncodedString()
    }

    private static func flutterError(_ error: Error) -> FlutterError {
        let ns = error as NSError
        let la = ns.domain == LAErrorDomain
        let status = ns.domain == NSOSStatusErrorDomain ? OSStatus(truncatingIfNeeded: ns.code) : nil
        let cancelled = [LAError.userCancel, .appCancel, .systemCancel].map(\.rawValue)
        if (la && cancelled.contains(ns.code)) || status == errSecUserCanceled {
            return FlutterError(code: "cancelled", message: ns.localizedDescription, details: nil)
        }
        if la || status == errSecAuthFailed {
            return FlutterError(code: "denied", message: ns.localizedDescription, details: nil)
        }
        return FlutterError(code: "failed", message: String(describing: error), details: nil)
    }
}
