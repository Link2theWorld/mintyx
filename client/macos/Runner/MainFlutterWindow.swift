import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
    private var hiddenAtLaunch = false
    private var fileDrop: FileDropChannel?

    override func awakeFromNib() {
        let flutterViewController = FlutterViewController()
        let windowFrame = self.frame
        self.contentViewController = flutterViewController
        self.setFrame(windowFrame, display: true)
        
        RegisterGeneratedPlugins(registry: flutterViewController)
        let sessionChannel = FlutterMethodChannel(
            name: "com.follow.clash/session",
            binaryMessenger: flutterViewController.engine.binaryMessenger
        )
        sessionChannel.setMethodCallHandler { call, result in
            guard call.method == "isSessionEnding" else {
                result(FlutterMethodNotImplemented)
                return
            }
            result((NSApp.delegate as? AppDelegate)?.isSessionEnding ?? false)
        }
        LoginKeyChannel.register(with: flutterViewController.engine.binaryMessenger)
        DefaultBrowserChannel.register(with: flutterViewController.engine.binaryMessenger)
        PrivacyChannel.register(with: flutterViewController.engine.binaryMessenger)
        RootCertificateChannel.register(with: flutterViewController.engine.binaryMessenger)
        fileDrop = FileDropChannel(
            messenger: flutterViewController.engine.binaryMessenger,
            view: flutterViewController.view
        )
        registerForDraggedTypes([.fileURL])
        super.awakeFromNib()
    }
    override public func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        super.order(place, relativeTo: otherWin)
        // Only the first order hides the window, which Dart shows once it is configured.
        if !hiddenAtLaunch {
            hiddenAtLaunch = true
            setIsVisible(false)
        }
    }
}

/// The window itself takes the drags, so no view has to lie over Flutter's.
extension MainFlutterWindow: NSDraggingDestination {
    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileDrop?.entered(sender) ?? []
    }

    func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileDrop?.updated(sender) ?? []
    }

    func draggingExited(_ sender: NSDraggingInfo?) {
        fileDrop?.left()
    }

    func draggingEnded(_ sender: NSDraggingInfo) {
        fileDrop?.left()
    }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        fileDrop?.dropped(sender) ?? false
    }
}
