import 'dart:convert';

import 'package:fl_clash/common/ai_software.dart';
import 'package:fl_clash/common/ai_talks.dart';
import 'package:fl_clash/common/host_diagnostics.dart';
import 'package:fl_clash/core/event.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ai_activity.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

AiMachine _machine(int talks) =>
    AiMachine(talks: {AiVendor.claude: (talks: talks, subtasks: 0)});

TrackerInfo _connection(String id, {String app = 'CodexBar'}) => TrackerInfo(
  id: id,
  start: DateTime(2026, 12, 24),
  metadata: Metadata(
    host: 'api.anthropic.com',
    process: app,
    processPath: '/Applications/$app.app/Contents/MacOS/$app',
  ),
  chains: const [],
  rule: '',
  rulePayload: '',
);

void main() {
  test('each level starts where the one before ends', () {
    const limits = (calm: 3, busy: 5);
    expect(
      [for (var talks = 0; talks < 8; talks++) limits.levelOf(talks)],
      [
        ...List.filled(4, AiLevel.calm),
        ...List.filled(2, AiLevel.busy),
        ...List.filled(2, AiLevel.danger),
      ],
    );
  });

  test('stored limits that make no sense still leave three levels', () {
    final container = ProviderContainer(
      overrides: [
        appSettingProvider.overrideWithBuild(
          (_, _) => const AppSettingProps(aiCalmTalks: 0, aiBusyTalks: -4),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(aiLimitsProvider), (calm: 1, busy: 2));
  });

  test('the strictest vendor about several accounts is named', () {
    const activity = AiActivity(
      machine: AiMachine(
        accounts: {
          AiVendor.claude: 1,
          AiVendor.codex: 5,
          AiVendor.antigravity: 2,
        },
      ),
    );
    expect(activity.manyAccounts, (vendor: AiVendor.antigravity, count: 2));
  });

  group('watch', () {
    late int reads;
    late Future<AiMachine> Function()? read;

    setUp(() {
      reads = 0;
      read = () async => _machine(++reads);
    });

    ProviderContainer watching() {
      final container = ProviderContainer(
        overrides: [
          aiMachineReaderProvider.overrideWithValue(read),
          userIdleReaderProvider.overrideWithValue(() => null),
        ],
      );
      container.read(aiActivityStateProvider.notifier).watch();
      return container;
    }

    testWidgets('looks often while shown and seldom while hidden', (
      tester,
    ) async {
      final container = watching();
      await tester.pump();
      expect(container.read(aiActivityStateProvider).most, 1);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
      expect(reads, 4);
      container.read(appVisibleProvider.notifier).shown = false;
      await tester.pump(const Duration(seconds: 5));
      final hidden = reads;
      for (var i = 0; i < 36; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
      expect(reads, hidden + 3);
      container.read(appVisibleProvider.notifier).shown = true;
      await tester.pump();
      expect(reads, hidden + 4, reason: 'nothing stale when shown again');
      container.dispose();
    });

    testWidgets('keeps the last count, and goes on, when a look fails', (
      tester,
    ) async {
      read = () async => ++reads == 2 ? throw StateError('no') : _machine(3);
      final container = watching();
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 2);
      expect(container.read(aiActivityStateProvider).most, 3);
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 3);
      container.dispose();
    });

    test('lists a program as soon as its connection is seen', () async {
      final container = watching();
      addTearDown(container.dispose);
      for (final connection in [
        _connection('1'),
        _connection('2', app: 'Claude'),
      ]) {
        coreEventManager.sendEvent(
          CoreEvent(
            type: CoreEventType.request,
            data: json.decode(json.encode(connection)),
          ),
        );
      }
      await pumpEventQueue();
      final activity = container.read(aiActivityStateProvider);
      expect(activity.callers.single.name, 'CodexBar');
      expect(activity.calls, 1);
      expect(activity.most, 1);
    });

    test('stays off where no agent can run beside the app', () async {
      read = null;
      final container = watching();
      addTearDown(container.dispose);
      await pumpEventQueue();
      expect(coreEventManager.hasListeners, isFalse);
      expect(container.read(aiActivityStateProvider).isAbsent, isTrue);
    });

    testWidgets('tracks remote session and degrades on session read failure', (
      tester,
    ) async {
      var session = const SessionActivity(isRemoteSession: true);
      var fail = false;
      final container = ProviderContainer(
        overrides: [
          aiMachineReaderProvider.overrideWithValue(
            () async => const AiMachine(
              talks: {
                AiVendor.claude: (talks: 1, subtasks: 0),
                AiVendor.codex: (talks: 3, subtasks: 0),
              },
            ),
          ),
          userIdleReaderProvider.overrideWithValue(() => null),
          sessionActivityReaderProvider.overrideWithValue(
            () async => fail ? throw StateError('session err') : session,
          ),
        ],
      );
      container.read(aiActivityStateProvider.notifier).watch();
      await tester.pump();
      expect(
        container.read(aiActivityStateProvider).remoteSession,
        AiVendor.codex,
      );

      session = const SessionActivity();
      await tester.pump(const Duration(seconds: 5));
      expect(container.read(aiActivityStateProvider).remoteSession, isNull);

      fail = true;
      await tester.pump(const Duration(seconds: 5));
      expect(container.read(aiActivityStateProvider).most, 3);
      container.dispose();
    });
  });
}
