import 'dart:convert';

import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _json(String text) =>
    json.decode(text) as Map<String, Object?>;

void main() {
  test(
    'PanelServer keeps only non-secret fields for direct and ssh servers',
    () {
      const direct = PanelServer(
        id: '1',
        name: 'Tokyo',
        url: 'https://panel.example.com/mintyx',
        fingerprint: 'ab',
      );
      final decodedDirect = PanelServer.fromJson(
        _json(json.encode(direct.toJson())),
      );
      expect(decodedDirect, direct);
      expect(direct.isSsh, isFalse);
      expect(direct.host, 'panel.example.com');
      expect(direct.isPlainHttp, isFalse);
      expect(direct.isPinned, isTrue);
      expect(
        PanelServer.fromJson(const {'id': '2', 'name': 'a', 'url': 'http://h'}),
        const PanelServer(id: '2', name: 'a', url: 'http://h'),
      );

      const ssh = PanelServer(
        id: '3',
        name: 'Osaka',
        transport: PanelTransport.ssh,
        sshHost: '203.0.113.7',
        sshPort: 2222,
        sshUser: 'mintyx-link',
        sshHostKey: 'ssh-ed25519 AAAA',
        panelAddress: '127.0.0.1:8088',
        visitorProfiles: {5: 9001},
      );
      final encodedSsh = _json(json.encode(ssh.toJson()));
      expect(encodedSsh.keys, isNot(contains('token')));
      expect(encodedSsh.keys, isNot(contains('privateKey')));
      expect(PanelServer.fromJson(encodedSsh), ssh);
      expect(ssh.isSsh, isTrue);
      expect(ssh.isPlainHttp, isFalse);
      expect(ssh.isPinned, isTrue);
      expect(ssh.host, '203.0.113.7');
    },
  );

  test('PanelSettings reads GET /api/settings', () {
    expect(
      PanelSettings.fromJson(
        _json('{"subscriptionBaseUrl": "https://sub.example.com"}'),
      ).subscriptionBaseUrl,
      'https://sub.example.com',
    );
    expect(PanelSettings.fromJson(const {}).subscriptionBaseUrl, isEmpty);
  });

  test('PanelStatus reads GET /api/status', () {
    final status = PanelStatus.fromJson(
      _json('''
        {"panelStartedAt": "2026-12-01T08:00:00Z", "lineCount": 4,
         "clientCount": 9, "activeClientCount": 7,
         "totalUp": 1073741824, "totalDown": 3221225472}
      '''),
    );
    expect(status.lineCount, 4);
    expect(status.clientCount, 9);
    expect(status.activeClientCount, 7);
    expect(status.total, 4294967296);
  });

  test('PanelEngine reads GET /api/engine', () {
    final engine = PanelEngine.fromJson(
      _json('''
        {"running": true, "pid": 812, "startedAt": "2026-12-01T08:00:05Z",
         "lastExit": "", "restarts": 2, "version": "25.10.15",
         "binaryFound": true, "naive": null}
      '''),
    );
    expect(engine.running, isTrue);
    expect(engine.version, '25.10.15');
    expect(engine.restarts, 2);
    expect(engine.startedAt, DateTime.utc(2026, 12, 1, 8, 0, 5));

    final stopped = PanelEngine.fromJson(
      _json('{"running": false, "startedAt": null, "binaryFound": false}'),
    );
    expect(stopped.running, isFalse);
    expect(stopped.startedAt, isNull);
    expect(stopped.version, isEmpty);
  });

  test('PanelEngine reads how it matches round trips, also a trouble it does '
      'not know; an older panel says nothing of it', () {
    final engine = PanelEngine.fromJson(
      _json('''
        {"running": true, "binaryFound": true,
         "rtt": {"xray": true, "caddy": false, "wanted": true,
                 "interfaces": ["eth0"], "problem": "newer",
                 "detail": "tc: busy", "connections": 12}}
      '''),
    );
    expect(
      engine.rtt,
      const PanelRtt(
        xray: true,
        wanted: true,
        interfaces: ['eth0'],
        problem: 'newer',
        detail: 'tc: busy',
        connections: 12,
      ),
    );
    expect(PanelEngine.fromJson(_json('{"running": true}')).rtt, isNull);
  });

  test('a Shadowsocks line goes back with its method, and with matchRtt only '
      'to a panel that has it', () {
    for (final block in [
      {'method': '2022-blake3-aes-256-gcm', 'matchRtt': true},
      {'method': '2022-blake3-aes-256-gcm'},
    ]) {
      final line = PanelLine.fromJson({
        'id': 4,
        'name': 'Last hop',
        'protocol': 'shadowsocks',
        'port': 8388,
        'shadowsocks': block,
      });
      expect(line.shadowsocks?.matchRtt, block['matchRtt']);
      expect(line.toInput().toJson()['shadowsocks'], block);
    }
  });

  test('PanelSockopt sends sendRtt only when it has one', () {
    const options = {
      'tcpFastOpen': false,
      'keepAliveIdle': 30,
      'keepAliveInterval': 0,
      'congestion': 'bbr',
    };
    for (final sockopt in [
      options,
      {...options, 'sendRtt': false},
    ]) {
      expect(PanelSockopt.fromJson(sockopt).sendRtt, sockopt['sendRtt']);
      expect(PanelSockopt.fromJson(sockopt).toJson(), sockopt);
    }
  });

  test('PanelLine reads a line from GET /api/lines', () {
    final line = PanelLine.fromJson(
      _json('''
        {"id": 3, "name": "东京直连", "protocol": "vless-reality",
         "port": 443, "enabled": false, "host": "", "listen": "",
         "createdAt": "2026-11-02T00:00:00Z",
         "reality": {"serverName": "example.com"}, "firewall": "open"}
      '''),
    );
    expect(line.id, 3);
    expect(line.name, '东京直连');
    expect(line.protocol, 'vless-reality');
    expect(line.port, 443);
    expect(line.enabled, isFalse);
  });

  test('PanelVisitor reads a client from GET /api/clients', () {
    final visitor = PanelVisitor.fromJson(
      _json('''
        {"id": 5, "name": "Alice", "disabled": "quota",
         "quotaBytes": 10737418240, "expiresAt": null,
         "usedUp": 100, "usedDown": 900, "quotaResetDay": 1,
         "nextResetAt": "2027-01-01T00:00:00Z", "exitId": 0,
         "hasHy2Secret": false, "lineIds": [1, 2]}
      '''),
    );
    expect(visitor.id, 5);
    expect(visitor.quotaBytes, 10737418240);
    expect(visitor.used, 1000);
    expect(visitor.isEnabled, isFalse);
    expect(visitor.canToggle, isFalse);
    expect(visitor.expiresAt, isNull);

    expect(
      PanelVisitor.fromJson(const {'id': 6, 'disabled': 'manual'}).canToggle,
      isTrue,
    );
    expect(PanelVisitor.fromJson(const {'id': 7}).isEnabled, isTrue);
  });

  test('PanelServer keeps its group on this device; one saved before groups '
      'has none', () {
    const grouped = PanelServer(
      id: '1',
      name: 'Tokyo',
      url: 'https://panel.example.com',
      group: 'Asia',
    );

    expect(PanelServer.fromJson(_json(json.encode(grouped.toJson()))), grouped);
    expect(
      PanelServer.fromJson(const {'id': '2', 'name': 'a', 'url': 'http://h'}),
      isA<PanelServer>().having((server) => server.group, 'group', isEmpty),
    );
  });

  test('PanelEngine counts the restarts of the last hour; an older panel '
      'reports none', () {
    expect(
      PanelEngine.fromJson(
        _json('{"running": true, "restarts": 7, "recentRestarts": 3}'),
      ).recentRestarts,
      3,
    );
    expect(
      PanelEngine.fromJson(
        _json('{"running": true, "restarts": 7}'),
      ).recentRestarts,
      0,
    );
  });

  test('PanelVisitor tells a visitor never seen from a panel too old to '
      'say', () {
    final seen = PanelVisitor.fromJson(
      _json('{"id": 5, "lastActiveAt": "2026-12-07T09:30:00.123456789Z"}'),
    );
    expect(seen.reportsLastActive, isTrue);
    expect(seen.lastActiveAt, DateTime.utc(2026, 12, 7, 9, 30, 0, 123, 456));
    expect(seen.toJson().keys, isNot(contains('reportsLastActive')));

    final never = PanelVisitor.fromJson(
      _json('{"id": 6, "lastActiveAt": null}'),
    );
    expect(never.reportsLastActive, isTrue);
    expect(never.lastActiveAt, isNull);

    final untold = PanelVisitor.fromJson(const {'id': 7});
    expect(untold.reportsLastActive, isFalse);
    expect(untold.lastActiveAt, isNull);
  });

  test('PanelHostHealth reads GET /api/host/health, readings the host could '
      'not take left out', () {
    final health = PanelHostHealth.fromJson(
      _json('''
        {"uptimeSec": 273600, "load": [0.52, 0.4, 3], "cpus": 2,
         "memTotal": 2147483648, "memAvailable": 107374182,
         "swapTotal": 0, "swapFree": 0,
         "disks": [{"mount": "/", "total": 21474836480, "free": 858993459}],
         "level": "danger",
         "issues": [{"kind": "memory", "level": "danger"},
                    {"kind": "disk", "level": "warn", "target": "/"}],
         "alertError": "smtp: connection refused"}
      '''),
    );
    expect(health.uptimeSec, 273600);
    expect(health.load, [0.52, 0.4, 3]);
    expect(health.cpus, 2);
    expect(health.memTotal, 2147483648);
    expect(health.memAvailable, 107374182);
    expect(health.swapTotal, 0);
    expect(health.disks, [
      const PanelHostDisk(mount: '/', total: 21474836480, free: 858993459),
    ]);
    expect(health.level, 'danger');
    expect(health.issues, [
      const PanelHostIssue(kind: 'memory', level: 'danger'),
      const PanelHostIssue(kind: 'disk', level: 'warn', target: '/'),
    ]);

    final bare = PanelHostHealth.fromJson(
      _json('{"cpus": 1, "level": "ok", "issues": []}'),
    );
    expect(bare.uptimeSec, isNull);
    expect(bare.load, isNull);
    expect(bare.memTotal, isNull);
    expect(bare.memAvailable, isNull);
    expect(bare.disks, isEmpty);
    expect(bare.issues, isEmpty);
  });
}
