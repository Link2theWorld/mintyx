import 'package:fl_clash/common/app_ports.dart';
import 'package:flutter/services.dart';

/// Files the desktop runner sees dragged over the window. It goes by the last
/// answer given here, so a drop is put to its target anew.
class FileDrop implements FileDropPort {
  FileDrop() {
    _channel.setMethodCallHandler(_onCall);
  }

  static const _channel = MethodChannel('com.follow.clash/file_drop');

  final _targets = <FileDropTarget>[];

  @override
  void add(FileDropTarget target) => _targets.add(target);

  @override
  void remove(FileDropTarget target) => _targets.remove(target);

  Future<bool> _onCall(MethodCall call) async {
    final targets = _targets.toList();
    if (call.method == 'leave') {
      for (final target in targets) {
        target.dragLeft();
      }
      return true;
    }
    final {'x': double x, 'y': double y} = call.arguments as Map;
    final at = Offset(x, y);
    switch (call.method) {
      case 'over':
        var taken = false;
        for (final target in targets) {
          taken = target.dragOver(at) || taken;
        }
        return taken;
      case 'drop':
        final paths = ((call.arguments as Map)['paths'] as List).cast<String>();
        for (final target in targets) {
          target.dragLeft();
        }
        return targets.any((target) => target.drop(at, paths));
      default:
        throw MissingPluginException(call.method);
    }
  }
}
