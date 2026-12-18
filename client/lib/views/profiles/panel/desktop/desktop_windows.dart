import 'dart:math' as math;

import 'package:fl_clash/views/profiles/panel/desktop/desktop_apps.dart';
import 'package:flutter/widgets.dart';

const panelWindowMinSize = Size(380, 320);

/// How much of a window stays on the desktop however far it is dragged off.
const _keptOnDesktop = 96.0;
const _cascade = Offset(28, 28);
const _margin = 24.0;

/// One window of a panel desktop. Its frame is a listenable of its own, so a
/// drag moves the window without building anything else.
class PanelWindow {
  PanelWindow._(this.app, Rect frame) : frame = ValueNotifier(frame);

  final PanelDesktopApp app;
  final ValueNotifier<Rect> frame;
  GlobalKey<NavigatorState>? _navigatorKey;

  NavigatorState? get navigator => _navigatorKey?.currentState;

  void attachNavigator(GlobalKey<NavigatorState> key) => _navigatorKey = key;

  void detachNavigator(GlobalKey<NavigatorState> key) {
    if (identical(_navigatorKey, key)) {
      _navigatorKey = null;
    }
  }

  /// How many sheets and dialogs are up over the window's pages: while any
  /// is, the window stays open, as macOS keeps a window with a sheet.
  int sheetsUp = 0;

  bool get hasSheet => sheetsUp > 0;

  Rect? _unzoomed;
  var _minimized = false;
  var _closing = false;

  bool get isZoomed => _unzoomed != null;

  bool get isMinimized => _minimized;

  /// On its way out: it plays its exit and then goes.
  bool get isClosing => _closing;

  bool get isShown => !_minimized && !_closing;
}

/// The windows open on a panel desktop, frontmost last.
class PanelWindows extends ChangeNotifier {
  final _windows = <PanelWindow>[];
  var _bounds = Rect.zero;
  var _zoomArea = Rect.zero;

  List<PanelWindow> get windows => List.unmodifiable(_windows);

  PanelWindow? get focused {
    for (final window in _windows.reversed) {
      if (window.isShown) {
        return window;
      }
    }
    return null;
  }

  PanelWindow? windowOf(PanelDesktopApp app) {
    for (final window in _windows) {
      if (window.app == app && !window.isClosing) {
        return window;
      }
    }
    return null;
  }

  Iterable<PanelDesktopApp> get openApps =>
      _windows.where((window) => !window.isClosing).map((window) => window.app);

  /// Where windows live, and the part of it a zoomed window fills, clear of
  /// the dock. Windows that fall off a smaller desktop come back onto it.
  void layOut({required Rect bounds, required Rect zoomArea}) {
    if (bounds == _bounds && zoomArea == _zoomArea) {
      return;
    }
    _bounds = bounds;
    _zoomArea = zoomArea;
    for (final window in _windows) {
      window.frame.value = window.isZoomed
          ? zoomArea
          : _kept(_fitted(window.frame.value));
    }
  }

  PanelWindow open(PanelDesktopApp app) {
    final existing = windowOf(app);
    if (existing != null) {
      existing._minimized = false;
      _raise(existing);
      notifyListeners();
      return existing;
    }
    final window = PanelWindow._(app, _placed(app.windowSize));
    _windows.add(window);
    notifyListeners();
    return window;
  }

  void focus(PanelWindow window) {
    if (identical(focused, window) || window.isClosing) {
      return;
    }
    window._minimized = false;
    _raise(window);
    notifyListeners();
  }

  void minimize(PanelWindow window) {
    if (!window.isShown) {
      return;
    }
    window._minimized = true;
    notifyListeners();
  }

  void close(PanelWindow window) {
    if (window.isClosing || window.hasSheet) {
      return;
    }
    window._closing = true;
    notifyListeners();
  }

  void remove(PanelWindow window) {
    if (_windows.remove(window)) {
      notifyListeners();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => window.frame.dispose(),
      );
    }
  }

  void closeWhere(bool Function(PanelDesktopApp app) test) {
    var changed = false;
    for (final window in _windows) {
      if (!window.isClosing && test(window.app)) {
        window._closing = true;
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
  }

  void toggleZoom(PanelWindow window) {
    final unzoomed = window._unzoomed;
    if (unzoomed != null) {
      window._unzoomed = null;
      window.frame.value = _kept(_fitted(unzoomed));
    } else {
      window._unzoomed = window.frame.value;
      window.frame.value = _zoomArea;
    }
    _raise(window);
    notifyListeners();
  }

  void move(PanelWindow window, Offset delta) {
    final frame = window._unzoomed != null
        ? _leaveZoom(window, delta)
        : window.frame.value.shift(delta);
    window.frame.value = _kept(frame);
  }

  /// A window dragged out of zoom takes its old size back under the pointer.
  Rect _leaveZoom(PanelWindow window, Offset delta) {
    final zoomed = window.frame.value;
    final size = window._unzoomed!.size;
    window._unzoomed = null;
    final left = zoomed.left + (zoomed.width - size.width) / 2;
    return Rect.fromLTWH(
      left,
      zoomed.top,
      size.width,
      size.height,
    ).shift(delta);
  }

  void resize(PanelWindow window, Alignment grip, Offset delta) {
    window._unzoomed = null;
    final frame = window.frame.value;
    var left = frame.left;
    var top = frame.top;
    var right = frame.right;
    var bottom = frame.bottom;
    const min = panelWindowMinSize;
    if (grip.x < 0) {
      left = math.min(left + delta.dx, right - min.width);
    } else if (grip.x > 0) {
      right = math.max(right + delta.dx, left + min.width);
    }
    if (grip.y < 0) {
      top = math.min(
        math.max(top + delta.dy, _bounds.top),
        bottom - min.height,
      );
    } else if (grip.y > 0) {
      bottom = math.max(bottom + delta.dy, top + min.height);
    }
    window.frame.value = Rect.fromLTRB(left, top, right, bottom);
  }

  void _raise(PanelWindow window) {
    _windows
      ..remove(window)
      ..add(window);
  }

  Rect _fitted(Rect frame) {
    final room = _bounds.deflate(_margin);
    if (room.isEmpty) {
      return frame;
    }
    final width = frame.width
        .clamp(math.min(panelWindowMinSize.width, room.width), room.width)
        .toDouble();
    final height = frame.height
        .clamp(math.min(panelWindowMinSize.height, room.height), room.height)
        .toDouble();
    return frame.topLeft & Size(width, height);
  }

  Rect _placed(Size size) {
    final room = _zoomArea.isEmpty ? _bounds : _zoomArea;
    final fitted = _fitted(Offset.zero & size).size;
    final anchor = focused?.frame.value.topLeft;
    var origin = anchor == null
        ? Offset(
            room.left + (room.width - fitted.width) / 2,
            room.top + math.max(_margin, (room.height - fitted.height) / 3),
          )
        : anchor + _cascade;
    if (origin.dx + fitted.width > room.right - _margin ||
        origin.dy + fitted.height > room.bottom) {
      origin = room.topLeft + const Offset(_margin * 2, _margin);
    }
    return _kept(origin & fitted);
  }

  /// Keeps the title strip under the menu bar's edge and enough of the window
  /// on the desktop to drag it back.
  Rect _kept(Rect frame) {
    if (_bounds.isEmpty) {
      return frame;
    }
    final dx = frame.left
        .clamp(
          _bounds.left - frame.width + _keptOnDesktop,
          math.max(_bounds.left, _bounds.right - _keptOnDesktop),
        )
        .toDouble();
    final dy = frame.top
        .clamp(
          _bounds.top,
          math.max(_bounds.top, _bounds.bottom - _keptOnDesktop),
        )
        .toDouble();
    return Offset(dx, dy) & frame.size;
  }

  @override
  void dispose() {
    for (final window in _windows) {
      window.frame.dispose();
    }
    super.dispose();
  }
}
