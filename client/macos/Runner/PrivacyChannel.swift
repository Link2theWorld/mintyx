import Carbon
import CoreLocation
import FlutterMacOS

/// Whether the location service is on, and the input methods switched on here.
enum PrivacyChannel {
    static func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(
            name: "com.follow.clash/privacy",
            binaryMessenger: messenger
        )
        channel.setMethodCallHandler { call, result in
            guard call.method == "read" else {
                result(FlutterMethodNotImplemented)
                return
            }
            // Input sources answer on the main thread only, and the location service blocks it.
            let methods = inputMethods()
            DispatchQueue.global(qos: .userInitiated).async {
                let location = CLLocationManager.locationServicesEnabled()
                DispatchQueue.main.async {
                    result(["location": location, "inputMethods": methods])
                }
            }
        }
    }

    private static func inputMethods() -> [[String: String]] {
        let kinds = [kTISTypeKeyboardInputMode, kTISTypeKeyboardInputMethodWithoutModes].map { $0! as String }
        let sources = TISCreateInputSourceList(nil, false)?.takeRetainedValue() as? [TISInputSource] ?? []
        return sources.compactMap { source in
            guard let kind = value(kTISPropertyInputSourceType, of: source) as? String, kinds.contains(kind),
                  let id = value(kTISPropertyInputSourceID, of: source) as? String,
                  let name = value(kTISPropertyLocalizedName, of: source) as? String
            else { return nil }
            var method = ["id": id, "name": name]
            method["language"] = (value(kTISPropertyInputSourceLanguages, of: source) as? [String])?.first
            return method
        }
    }

    private static func value(_ key: CFString, of source: TISInputSource) -> AnyObject? {
        TISGetInputSourceProperty(source, key).map { Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() }
    }
}
