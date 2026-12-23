import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' show join, posix;

import '../helpers/fake_panel.dart';
import '../helpers/panel_desk_samples.dart';
import '../helpers/preferences.dart';

const _tokyo = PanelServer(
  id: 'tokyo',
  name: 'Tokyo',
  url: 'https://tokyo.example.com',
  fingerprint: fakePanelCertificate,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePanels panels;
  late ProviderContainer container;
  late PanelDesk desk;
  final id = _tokyo.id;

  setUp(() async {
    panels = FakePanels();
    await mockPreferences({
      'panel_servers': json.encode([_tokyo]),
    });
    final store = FakeSecretStore()..secrets[id] = fakePanelToken;
    container = ProviderContainer(overrides: panels.overrides(store));
    addTearDown(container.dispose);
    await container.read(panelServersProvider.notifier).ensureLoaded();
    desk = container.read(panelDeskProvider.notifier);
  });

  Future<List<String>> names(String path) async => [
    for (final entry in (await container.read(
      panelFolderProvider(id, path).future,
    )).entries)
      entry.name,
  ];

  void keep(ProviderListenable<Object?> provider) =>
      container.listen(provider, (_, _) {}, onError: (_, _) {});

  Matcher conflict(String field) => throwsA(
    isA<PanelException>().having(
      (e) => e.conflictsOn(field),
      'conflicts on $field',
      isTrue,
    ),
  );

  test('Docker shows a container stopped, then gone', () async {
    keep(panelDockerProvider(id));
    final blog = PanelDeskSamples.blogId;
    await expectLater(desk.removeDockerContainer(id, blog), conflict('state'));
    await desk.runDockerAction(id, blog, 'stop');
    var docker = await container.read(panelDockerProvider(id).future);
    expect(docker.containers.firstWhere((c) => c.id == blog).isUp, isFalse);
    await desk.removeDockerContainer(id, blog);
    expect(await desk.pruneDocker(id), greaterThan(0));
    docker = await container.read(panelDockerProvider(id).future);
    expect(docker.containers.any((c) => c.id == blog), isFalse);
    expect(docker.images.every((image) => image.containers > 0), isTrue);
  });

  test('a moved file leaves one folder and shows in the other', () async {
    keep(panelFolderProvider(id, '/root'));
    keep(panelFolderProvider(id, '/root/下载'));
    expect(await names('/root'), contains('backup.sh'));
    expect(await names('/root/下载'), isEmpty);
    await desk.moveFile(id, '/root/backup.sh', '/root/下载/备份.sh');
    expect(await names('/root'), isNot(contains('backup.sh')));
    expect(await names('/root/下载'), ['备份.sh']);
    expect(
      (await container.read(
        panelTextFileProvider(id, '/root/下载/备份.sh').future,
      )).text,
      contains('restic'),
    );
  });

  test('a text saved against an old revision is refused and read '
      'again', () async {
    const path = '/root/待办事项.txt';
    keep(panelTextFileProvider(id, path));
    final opened = await container.read(panelTextFileProvider(id, path).future);
    panels.texts[path] = '别处改过';
    await expectLater(
      desk.saveTextFile(id, path, text: '我的', revision: opened.revision),
      conflict('revision'),
    );
    final latest = await container.read(panelTextFileProvider(id, path).future);
    expect(latest.text, '别处改过');
    await desk.saveTextFile(id, path, text: '我的', revision: latest.revision);
    expect(panels.texts[path], '我的');
  });

  test('a folder with files goes only when told to, a new one and an upload '
      'show at once', () async {
    keep(panelFolderProvider(id, '/root'));
    await expectLater(desk.deleteFile(id, '/root/照片备份'), conflict('notEmpty'));
    await desk.deleteFile(id, '/root/照片备份', recursive: true);
    await desk.createFolder(id, '/root/新相册');
    final folder = Directory.systemTemp.createTempSync('panel_desk');
    addTearDown(() => folder.deleteSync(recursive: true));
    final source = File(join(folder.path, 'a.txt'))..writeAsStringSync('你好');
    await desk.uploadFile(id, source, '/root/a.txt');
    await expectLater(
      desk.uploadFile(id, source, '/root/a.txt'),
      conflict('exists'),
    );
    expect(await names('/root'), containsAll(['新相册', 'a.txt']));
    expect(await names('/root'), isNot(contains('照片备份')));
    final back = File(join(folder.path, 'b.txt'));
    await desk.downloadFile(id, '/root/a.txt', back);
    expect(back.readAsStringSync(), '你好');
  });

  test('every other change shows in what it changed', () async {
    keep(panelSitesProvider(id, 'nginx'));
    keep(panelFail2banProvider(id));
    keep(panelIperf3Provider(id));
    keep(panelProcessesProvider(id));
    keep(panelHostNetworkProvider(id));
    keep(panelCodingAgentsProvider(id));
    keep(panelGraphLayoutProvider(id));
    await desk.createSite(
      id,
      'nginx',
      const PanelSiteInput(domain: 'new.example.com', target: '/var/www/new'),
    );
    final sites = await container.read(panelSitesProvider(id, 'nginx').future);
    expect(sites.sites.last.domains, ['new.example.com']);

    await desk.unbanAddress(id, '203.0.113.7');
    final fail2ban = await container.read(panelFail2banProvider(id).future);
    expect(fail2ban.bannedNow, 2);

    panels.settings = panels.settings.copyWith(publicHost: '');
    expect((await desk.listenIperf3(id)).host, 'tokyo.example.com');
    panels.settings = panels.settings.copyWith(publicHost: '203.0.113.10');
    expect((await desk.listenIperf3(id)).host, '203.0.113.10');
    expect(
      (await container.read(panelIperf3Provider(id).future)).listening?.port,
      5201,
    );
    await desk.stopIperf3(id);
    expect(
      (await container.read(panelIperf3Provider(id).future)).listening,
      isNull,
    );

    final processes = await container.read(panelProcessesProvider(id).future);
    await desk.endProcess(id, processes.last);
    expect(
      await container.read(panelProcessesProvider(id).future),
      hasLength(processes.length - 1),
    );

    await desk.openPort(id, 8080, 'tcp');
    await desk.setNetworkBoost(id, true);
    final network = await container.read(panelHostNetworkProvider(id).future);
    expect(network.firewall.ports.last.from, 8080);
    expect(network.boost.congestion, 'bbr');

    await desk.setCodingAgentModel(id, 'claude-code', 'opus');
    final agents = await container.read(panelCodingAgentsProvider(id).future);
    expect(agents.agents.first.model, 'opus');

    const layout = PanelGraphLayout(
      positions: {'internet': PanelGraphPoint(x: 1, y: 2)},
    );
    await desk.saveGraphLayout(id, layout);
    expect(await container.read(panelGraphLayoutProvider(id).future), layout);
  });

  test('an app installed or stopped elsewhere is read again', () async {
    final windows = {
      'docker': 'docker',
      'nginx': 'sites nginx',
      'caddy': 'sites caddy',
      'fail2ban': 'fail2ban',
      'vnstat': 'vnstat',
      'iperf3': 'iperf3',
      'codex': 'codingAgents',
    };
    keep(panelDockerProvider(id));
    keep(panelSitesProvider(id, 'nginx'));
    keep(panelSitesProvider(id, 'caddy'));
    keep(panelFail2banProvider(id));
    keep(panelVnstatProvider(id));
    keep(panelIperf3Provider(id));
    keep(panelCodingAgentsProvider(id));
    await pumpEventQueue();
    for (final MapEntry(key: app, value: call) in windows.entries) {
      panels.calls.clear();
      desk.appChanged(id, app);
      await pumpEventQueue();
      expect(panels.calls, contains(call), reason: app);
    }
  });

  test('the samples read as the panel would send them', () {
    Object? wire(Object? value) => json.decode(json.encode(value));
    final docker = PanelDeskSamples.docker();
    expect(PanelDocker.fromJson((wire(docker)! as Map).cast()), docker);
    final folders = PanelDeskSamples.folders();
    for (final path in folders.keys.where((path) => path != '/')) {
      expect(
        folders[posix.dirname(path)]!.where((entry) => entry.isFolder),
        contains(
          isA<PanelFileEntry>().having(
            (entry) => entry.name,
            'name',
            posix.basename(path),
          ),
        ),
      );
    }
  });
}
