import Cocoa
import FlutterMacOS

final class FileDropChannel {
    private let channel: FlutterMethodChannel
    private weak var view: NSView?
    /// Dart's last word on this drag, as AppKit wants an answer at once and asks again and again.
    private var taken = false
    private var drag = 0

    init(messenger: FlutterBinaryMessenger, view: NSView) {
        channel = FlutterMethodChannel(name: "com.follow.clash/file_drop", binaryMessenger: messenger)
        self.view = view
    }

    func entered(_ info: NSDraggingInfo) -> NSDragOperation {
        drag += 1
        taken = false
        return updated(info)
    }

    func updated(_ info: NSDraggingInfo) -> NSDragOperation {
        guard info.draggingSourceOperationMask.contains(.copy), let point = point(of: info) else { return [] }
        let asked = drag
        channel.invokeMethod("over", arguments: point) { [weak self] answer in
            guard let self, asked == self.drag else { return }
            self.taken = answer as? Bool ?? false
        }
        return taken ? .copy : []
    }

    func left() {
        drag += 1
        taken = false
        channel.invokeMethod("leave", arguments: nil)
    }

    func dropped(_ info: NSDraggingInfo) -> Bool {
        let files = info.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] ?? []
        guard taken, !files.isEmpty, var drop: [String: Any] = point(of: info) else { return false }
        drop["paths"] = files.map(\.path)
        channel.invokeMethod("drop", arguments: drop)
        return true
    }

    /// From the view's top left, in points, which are Flutter's logical pixels.
    private func point(of info: NSDraggingInfo) -> [String: Double]? {
        guard let view else { return nil }
        let point = view.convert(info.draggingLocation, from: nil)
        return ["x": point.x, "y": view.isFlipped ? point.y : view.bounds.height - point.y]
    }
}
