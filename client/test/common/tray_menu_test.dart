import 'dart:io';

import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/tray.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';
import 'package:rust_api/tray.dart';

import '../helpers/app_paths.dart';
import '../helpers/fake_tray_host.dart';

HotKeyAction _bind(HotAction action, PhysicalKeyboardKey key) {
  return HotKeyAction(
    action: action,
    key: key.usbHidUsage,
    modifiers: const {KeyboardModifier.control, KeyboardModifier.shift},
  );
}

TrayState _trayState({
  bool isStart = false,
  bool tunEnable = false,
  bool systemProxy = false,
  bool autoLaunch = false,
  bool showTrayTitle = false,
  bool monochromeTrayIcon = true,
  bool safeMode = false,
  bool strict = false,
  bool serverGone = false,
  GuardState guardState = GuardState.off,
  RecoveryPhase recovery = RecoveryPhase.none,
  Mode mode = Mode.rule,
  List<Group> groups = const [],
  Map<HotAction, HotKeyAction> hotKeys = const {},
}) {
  return TrayState(
    strict: strict,
    serverGone: serverGone,
    guardState: guardState,
    recovery: recovery,
    mode: mode,
    port: 7890,
    autoLaunch: autoLaunch,
    systemProxy: systemProxy,
    tunEnable: tunEnable,
    isStart: isStart,
    groups: groups,
    selectedMap: const {},
    showTrayTitle: showTrayTitle,
    monochromeTrayIcon: monochromeTrayIcon,
    safeMode: safeMode,
    hotKeys: hotKeys,
  );
}

Map<String, Object?> _describe(TrayItem item) {
  return {
    'id': item.id,
    'type': item.kind.name,
    'label': item.label,
    if (item.detail != null) 'detail': item.detail,
    'enabled': item.enabled,
    'checked': item.checked,
    'items': item.items.map(_describe).toList(),
  };
}

List<Map<String, Object?>> _items(TrayContent? content) {
  return content?.menu.map(_describe).toList() ?? const [];
}

Map<String, Object?> _item(TrayContent? content, String label) {
  return _items(content).firstWhere((item) => item['label'] == label);
}

List<String> _labels(TrayContent? content) {
  return [
    for (final item in _items(content))
      if (item['label'] case final String label when label.isNotEmpty) label,
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeTrayHost host;
  late ProviderContainer container;
  late AppTray tray;

  late Directory root;

  setUpAll(() async {
    root = Directory.systemTemp.createTempSync('tray_menu_test');
    await useAppPaths(root);
    loadAppLocalizations(const Locale('en'));
  });

  tearDownAll(() {
    // The shared system temp dir is not exclusively ours; another suite running
    // alongside this one can take the tree out from under the teardown, either
    // before the check or between the check and the delete.
    try {
      if (root.existsSync()) {
        root.deleteSync(recursive: true);
      }
    } on FileSystemException {
      return;
    }
  });

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    host = FakeTrayHost();
    tray = AppTray.forPlatform(isMacOS: true, isWindows: false);
    container = ProviderContainer();
    Tray.instance.resetForTesting(host);
  });

  tearDown(() {
    container.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  TrayContent? showCall() => host.lastShown;

  Future<void> update(TrayState trayState, {AppTray? on}) {
    return (on ?? tray).update(
      trayState: trayState,
      traffic: const Traffic(),
      read: container.read,
    );
  }

  test(
    'SystemAction.updateTray builds the menu without reading itself',
    () async {
      globalState.container = container;
      trayPort = tray;
      addTearDown(() => trayPort = null);

      await container.read(systemActionProvider.notifier).updateTray();

      expect(showCall(), isNotNull);
      expect(_labels(showCall()), contains(currentAppLocalizations.exit));
    },
  );

  test('SystemAction.updateTray logs a tray the platform refuses, with its '
      'reason, rather than throwing', () async {
    globalState.container = container;
    trayPort = tray;
    addTearDown(() => trayPort = null);
    final wasAttached = globalState.isAttach;
    globalState.isAttach = true;
    addTearDown(() => globalState.isAttach = wasAttached);
    host.showFailure = 'no status notifier watcher';

    await container.read(systemActionProvider.notifier).updateTray();

    expect(
      container.read(logsProvider).list.map((log) => log.payload),
      contains(contains('no status notifier watcher')),
    );
  });

  test('offers show, connect, the two routes and exit, nothing more', () async {
    await update(_trayState());

    final l10n = currentAppLocalizations;
    expect(_items(showCall()).map((item) => item['type'] ?? ''), [
      'action',
      'action',
      'separator',
      'checkbox',
      'checkbox',
      'separator',
      'checkbox',
      'separator',
      'action',
    ]);
    expect(_labels(showCall()), [
      l10n.show,
      l10n.connect,
      l10n.routingGlobal,
      l10n.routingChinaDirect,
      l10n.pauseProtection,
      l10n.exit,
    ]);
  });

  test('strict mode trades the pause for direct access while held', () async {
    final l10n = currentAppLocalizations;
    await update(_trayState(strict: true, guardState: GuardState.blocked));

    expect(_labels(showCall()), [
      l10n.show,
      l10n.connect,
      l10n.routingGlobal,
      l10n.routingChinaDirect,
      l10n.allowDirect,
      l10n.exit,
    ]);

    await update(_trayState(strict: true, isStart: true));

    expect(_labels(showCall()), isNot(contains(l10n.pauseProtection)));
    expect(_labels(showCall()), isNot(contains(l10n.allowDirect)));
  });

  test('connect flips to disconnect once the core is running', () async {
    await update(_trayState(isStart: true));

    final labels = _labels(showCall());
    final l10n = currentAppLocalizations;
    expect(labels, contains(l10n.disconnect));
    expect(labels, isNot(contains(l10n.connect)));
  });

  test('a lost run says whether its block holds, and what to do', () async {
    final l10n = currentAppLocalizations;
    for (final (recovery, guardState, strict, said, offered) in [
      (
        RecoveryPhase.reconnecting,
        GuardState.blocked,
        false,
        l10n.runReconnectingBlocked,
        [l10n.disconnect],
      ),
      (
        RecoveryPhase.gaveUp,
        GuardState.blocked,
        false,
        l10n.runLostBlocked,
        [l10n.reconnect, l10n.disconnect],
      ),
      (
        RecoveryPhase.gaveUp,
        GuardState.blocked,
        true,
        l10n.runLostBlocked,
        [l10n.reconnect],
      ),
      (
        RecoveryPhase.reconnecting,
        GuardState.exposed,
        false,
        l10n.runReconnecting,
        [l10n.disconnect],
      ),
      (
        RecoveryPhase.gaveUp,
        GuardState.off,
        false,
        l10n.runLost,
        [l10n.reconnect],
      ),
    ]) {
      await update(
        _trayState(recovery: recovery, guardState: guardState, strict: strict),
      );

      expect(showCall()!.toolTip, '$appName - $said');
      expect(_labels(showCall()).sublist(0, 2 + offered.length), [
        l10n.show,
        said,
        ...offered,
      ]);
      expect(_item(showCall(), said)['enabled'], isFalse);
    }
  });

  group('safe mode', () {
    test('keeps the same menu', () async {
      await update(_trayState(isStart: true, safeMode: true));

      final l10n = currentAppLocalizations;
      expect(_labels(showCall()), [
        l10n.show,
        l10n.disconnect,
        l10n.routingGlobal,
        l10n.routingChinaDirect,
        l10n.pauseProtection,
        l10n.exit,
      ]);
    });

    test('names the mode in the tooltip and ships the safe icon', () async {
      await update(_trayState(isStart: true, safeMode: true));

      final content = showCall()!;
      final l10n = currentAppLocalizations;
      expect(content.toolTip, '$appName (${l10n.safeMode})');
      expect(
        content.image.pngs.first,
        File('assets/images/tray/macos/status_4.png').readAsBytesSync(),
      );
    });
  });

  test('checks the route in use, reading direct as global', () async {
    final l10n = currentAppLocalizations;
    List<Object?> checked() => _items(showCall())
        .where((item) => item['checked'] == true)
        .map((item) => item['label'])
        .toList();

    await update(_trayState(mode: Mode.rule));
    expect(checked(), [l10n.routingChinaDirect]);

    await update(_trayState(mode: Mode.direct));
    expect(checked(), [l10n.routingGlobal]);
  });

  test('sends icon, tooltip and menu in a single show call', () async {
    await update(_trayState(isStart: true, tunEnable: true));

    expect(host.shown, hasLength(1));

    final content = host.shown.single;
    expect(content.toolTip, appName);
    expect(content.menu, isNotEmpty);
    expect(content.image.pngs, hasLength(Tray.variantScales.length));
    expect(content.image.pngs, everyElement(isNotEmpty));
    expect(content.image.template, isTrue);
  });

  test('says that the server in use left while it runs', () async {
    final l10n = currentAppLocalizations;
    await update(
      _trayState(
        isStart: true,
        serverGone: true,
        guardState: GuardState.protected,
      ),
    );
    expect(showCall()!.toolTip, '$appName - ${l10n.serverGone}');

    await update(
      _trayState(
        isStart: true,
        serverGone: true,
        guardState: GuardState.exposed,
      ),
    );
    expect(showCall()!.toolTip, '$appName - ${l10n.guardExposed}');

    await update(_trayState(serverGone: true));
    expect(showCall()!.toolTip, appName);
  });

  test('ships the color status icon once monochrome is off', () async {
    await update(
      _trayState(isStart: true, tunEnable: true, monochromeTrayIcon: false),
    );

    final content = showCall()!;
    expect(content.image.template, isFalse);
    expect(
      content.image.pngs.first,
      File('assets/images/tray/unix/status_3.png').readAsBytesSync(),
    );
  });

  test('skips the platform call when the tray state is unchanged', () async {
    await update(_trayState(isStart: true));
    await update(_trayState(isStart: true));

    expect(host.shown, hasLength(1));
  });

  test('menu item ids are stable across identical rebuilds', () async {
    await update(_trayState());
    final first = _items(showCall()).map((item) => item['id']).toList();

    host = FakeTrayHost();
    Tray.instance.resetForTesting(host);

    await update(_trayState());
    final second = _items(showCall()).map((item) => item['id']).toList();

    expect(second, first);
    expect(first.first, 1024);
  });

  test('shows each bound hotkey dimmed beside its entry', () async {
    await update(
      _trayState(
        isStart: true,
        hotKeys: {
          HotAction.view: _bind(HotAction.view, PhysicalKeyboardKey.keyV),
          HotAction.globalMode: _bind(
            HotAction.globalMode,
            PhysicalKeyboardKey.keyG,
          ),
          HotAction.start: _bind(HotAction.start, PhysicalKeyboardKey.keyS),
        },
      ),
    );

    final l10n = currentAppLocalizations;
    final call = showCall();
    expect(_item(call, l10n.show)['detail'], '⌃⇧V');
    expect(_item(call, l10n.routingGlobal)['detail'], '⌃⇧G');
    expect(_item(call, l10n.disconnect)['detail'], '⌃⇧S');
    expect(_item(call, l10n.exit), isNot(contains('detail')));
    expect(_item(call, l10n.routingChinaDirect), isNot(contains('detail')));
  });

  group('a platform that is not macOS', () {
    late AppTray windows;

    setUp(() {
      windows = AppTray.forPlatform(isMacOS: false, isWindows: true);
    });

    test('gets a plain icon and the same menu', () async {
      await update(_trayState(isStart: true), on: windows);

      expect(showCall()!.image.template, isFalse);
      expect(_labels(showCall()), hasLength(6));
    });

    test('joins modifiers with + in the hotkey hints', () async {
      await update(
        _trayState(
          hotKeys: {
            HotAction.view: _bind(HotAction.view, PhysicalKeyboardKey.keyV),
          },
        ),
        on: windows,
      );

      expect(
        _item(showCall(), currentAppLocalizations.show)['detail'],
        'Ctrl+Shift+V',
      );
    });

    test('never pushes a tray title', () async {
      await windows.updateTitle(showTrayTitle: true, traffic: const Traffic());

      expect(host.titles, isEmpty);
    });
  });
}
