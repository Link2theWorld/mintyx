import 'package:drift/native.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/event.dart';
import 'package:fl_clash/database/usage.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/usage.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/server_places.dart';
import 'package:fl_clash/providers/usage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_concord.dart';

/// Counts one more entry with each reading.
class _Action extends CommonAction {
  _Action(this.entries);

  final List<Object> Function() entries;

  @override
  Future<void> updateTraffic() async => coreEventManager.sendEvent(
    CoreEvent(type: CoreEventType.usage, data: entries()),
  );
}

const _chrome = '/Applications/Google Chrome.app/Contents';

TrackerInfo _request(String process, String path) => TrackerInfo(
  id: process,
  start: DateTime(2026, 12, 26),
  metadata: Metadata(process: process, processPath: path),
  chains: const [],
  rule: '',
  rulePayload: '',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final slot = DateTime(2026, 12, 26, 9, 45);
  final range = UsageRange(UsagePeriod.day, 0, slot);
  late UsageDatabase database;
  late ProviderContainer container;
  late List<Object> taken;

  setUp(() async {
    taken = [];
    final concord = await FakeConcord.open();
    usageDatabase = database = UsageDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        coreHandlerProvider.overrideWithValue(
          CoreController.scoped(concord.service),
        ),
        commonActionProvider.overrideWith(() => _Action(() => taken)),
        serverPlacesProvider.overrideWithValue([
          ServerPlace(
            label: 'Tokyo',
            nodes: const [Proxy(name: 'HTokyo', type: 'Hysteria2')],
          ),
        ]),
        appSettingProvider.overrideWithBuild(
          (_, _) => const AppSettingProps(recordsUsage: true),
        ),
      ],
    );
    container.read(usageRecorderProvider.notifier).watch();
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  UsageRecorder recorder() => container.read(usageRecorderProvider.notifier);

  Map<String, Object> entry({
    String app = 'Google Chrome',
    String site = 'Example.com',
    String node = 'HTokyo',
    int down = 10,
  }) => {
    'slot': slot.millisecondsSinceEpoch,
    'app': app,
    'domain': site,
    'node': node,
    'up': 1,
    'down': down,
  };

  Future<void> count(List<Map<String, Object>> entries) async {
    coreEventManager.sendEvent(
      CoreEvent(type: CoreEventType.usage, data: entries),
    );
    await pumpEventQueue();
  }

  Future<UsageReport> report({
    UsageFilter filter = const UsageFilter(),
    String search = '',
    int? bar,
  }) async {
    final provider = usageReportProvider(range, bar, filter, search);
    final held = container.listen(provider, (_, _) {});
    try {
      return await container.read(provider.future);
    } finally {
      held.close();
    }
  }

  Map<String, int> linesOf(UsageReport report, UsageDimension dimension) => {
    for (final line in report.lists[dimension]!.lines)
      line.name: line.bytes.total,
  };

  test('keeps what the Core counted and gathers it by its names', () async {
    recorder()
      ..onRequest(_request('Google Chrome', '$_chrome/MacOS/Google Chrome'))
      ..onRequest(
        _request('Chrome Helper', '$_chrome/Helper.app/Contents/MacOS/Helper'),
      );
    await count([
      entry(),
      entry(site: 'example.com'),
      entry(app: 'Chrome Helper', node: 'Tokyo hy2', down: 30),
      entry(app: 'curl', site: 'other.com', node: 'DIRECT', down: 2),
    ]);
    await recorder().store();

    final all = await report();
    expect(all.sum, (up: 4, down: 52));
    expect(all.bars[9], all.sum);
    expect(linesOf(all, UsageDimension.app), {'Google Chrome': 53, 'curl': 3});
    expect(linesOf(all, UsageDimension.server), {'Tokyo': 53, 'DIRECT': 3});
    expect(linesOf(all, UsageDimension.site), {
      'example.com': 53,
      'other.com': 3,
    });

    final narrowed = await report(
      filter: const UsageFilter(app: 'Google Chrome', server: 'Tokyo'),
    );
    expect(narrowed.sum.total, 53);
    expect(linesOf(narrowed, UsageDimension.site), {'example.com': 53});

    final searched = await report(search: 'other');
    expect(linesOf(searched, UsageDimension.site), {'other.com': 3});
    expect(linesOf(searched, UsageDimension.app), isEmpty);
    expect((await report(bar: 3)).sum, noUsage);
  });

  test('keeps nothing while it is off', () async {
    await count([entry()]);
    container
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(recordsUsage: false));
    await pumpEventQueue();
    await recorder().store();
    final before = (await report()).sum;
    expect(before.total, 11, reason: 'what was counted before is kept');
    await count([entry()]);
    await recorder().store();
    expect((await report()).sum, before);
  });

  test('stores later what the disk refused', () async {
    final broken = UsageDatabase(NativeDatabase.memory());
    await broken.customStatement(
      'CREATE TRIGGER full BEFORE INSERT ON usage_records '
      "BEGIN SELECT RAISE(ABORT, 'disk is full'); END",
    );
    final printed = <String>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add('$message');
    addTearDown(() => debugPrint = print);
    usageDatabase = broken;
    await count([entry()]);
    await recorder().store();
    expect(container.read(usageRecorderProvider), 0);
    expect(printed.single, contains('disk is full'));
    expect(printed.single, isNot(contains('example.com')));
    usageDatabase = database;
    await count([entry()]);
    await recorder().store();
    expect((await report()).sum, (up: 2, down: 20));
    await broken.close();
  });

  test('clearing forgets also what was not stored yet', () async {
    await count([entry()]);
    await recorder().store();
    await count([entry()]);
    await recorder().clear();
    await recorder().store();
    final cleared = await report();
    expect((cleared.sum, cleared.firstDay), (noUsage, null));
  });

  test('takes the last of a run before the Core stops', () async {
    container.read(coreStatusProvider.notifier).value = CoreStatus.connected;
    container.read(runTimeProvider.notifier).value = 1;
    await pumpEventQueue();
    taken = [entry()];
    await recorder().finish();
    expect((await report()).sum.total, 11);
  });
}
