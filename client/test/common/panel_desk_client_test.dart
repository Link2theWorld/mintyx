import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/audit_actions.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Reply = ({int status, Object? body});

typedef _Seen = ({String call, Map<String, String> query, Object? body});

const _Reply _done = (status: 204, body: null);

_Reply _ok(Object? body) => (status: 200, body: body);

_Reply _refused(int status, String code, String field, [String message = '']) =>
    (
      status: status,
      body: {
        'error': {'code': code, 'message': message, 'field': field},
      },
    );

class _Adapter implements HttpClientAdapter {
  _Adapter(this.replies);

  final Map<String, _Reply> replies;
  final requests = <_Seen>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final bytes = requestStream == null
        ? null
        : await requestStream.expand((chunk) => chunk).toList();
    final call = '${options.method} ${options.uri.toString().split('?').first}'
        .replaceFirst('https://panel.example.com/', '');
    requests.add((
      call: call,
      query: options.uri.queryParameters,
      body: bytes == null || bytes.isEmpty
          ? null
          : json.decode(utf8.decode(bytes)),
    ));
    final reply = replies[call] ?? _refused(404, 'not_found', '', 'no $call');
    return ResponseBody.fromString(
      reply.body == null ? '' : json.encode(reply.body),
      reply.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

({PanelApi api, _Adapter panel}) _panel(Map<String, _Reply> replies) {
  final panel = _Adapter(replies);
  return (
    api: PanelApi(
      url: 'https://panel.example.com',
      token: 'mtx_token',
      findProxy: (_) => 'DIRECT',
      adapter: panel,
    ),
    panel: panel,
  );
}

Matcher _fails(int status, String field) => throwsA(
  isA<PanelException>()
      .having((e) => e.status, 'status', status)
      .having((e) => e.field, 'field', field),
);

void main() {
  test('reads Docker and changes one container or image at a time', () async {
    final (:api, :panel) = _panel({
      'GET api/docker': _ok({
        'supported': true,
        'installed': true,
        'running': true,
        'version': '26.1.5',
        'containers': [
          {
            'id': 'ab12',
            'name': 'blog',
            'image': 'nginx:alpine',
            'state': 'running',
            'ports': [
              {
                'address': '0.0.0.0',
                'host': 8080,
                'container': 80,
                'proto': 'tcp',
              },
            ],
            'createdAt': '2026-12-20T08:00:00Z',
          },
          {'id': 'cd34', 'state': 'exited', 'createdAt': null},
        ],
        'images': [
          {'id': 'sha256:ef', 'name': 'nginx:alpine', 'size': 52428800},
        ],
        'usage': [
          {'kind': 'images', 'size': 52428800, 'reclaimable': 0},
        ],
      }),
      'GET api/docker/stats': _ok({
        'containers': [
          {'id': 'ab12', 'cpuPercent': 0, 'memUsed': 4096},
        ],
      }),
      'GET api/docker/containers/ab12/log': _ok({
        'lines': ['ready'],
      }),
      'POST api/docker/containers/ab12/restart': _done,
      'DELETE api/docker/containers/cd34': _done,
      'DELETE api/docker/images/sha256%3Aef': _done,
      'POST api/docker/prune': _ok({'freed': 1024}),
    });

    final docker = await api.docker();
    expect(docker.containers.first.ports.single.host, 8080);
    expect([for (final c in docker.containers) c.isUp], [true, false]);
    expect(docker.images.single.size, 52428800);
    expect((await api.dockerStats()).single.cpuPercent, 0.0);
    expect(await api.dockerLog('ab12'), ['ready']);
    await api.runDockerAction('ab12', 'restart');
    await api.removeDockerContainer('cd34');
    await api.removeDockerImage('sha256:ef');
    expect(await api.pruneDocker(), 1024);
    expect(panel.requests, hasLength(7));
  });

  test('adds, changes and removes a site under its own server', () async {
    const site = {
      'id': 'blog.example.com-80',
      'domains': ['blog.example.com'],
      'ports': [80],
      'kind': 'proxy',
      'target': 'http://127.0.0.1:3000',
      'managed': true,
    };
    final (:api, :panel) = _panel({
      'GET api/sites/nginx': _ok({
        'supported': true,
        'installed': true,
        'running': true,
        'configOk': false,
        'configError': 'unexpected "}"',
        'sites': [site],
      }),
      'POST api/sites/caddy': (status: 201, body: site),
      'PUT api/sites/caddy/blog.example.com-80': _ok(site),
      'DELETE api/sites/caddy/blog.example.com-80': _done,
      'POST api/sites/caddy/reload': _done,
      'GET api/sites/caddy/log': _ok({'lines': <String>[]}),
    });

    final sites = await api.sites('nginx');
    expect(sites.configOk, isFalse);
    expect(sites.sites.single.managed, isTrue);
    const input = PanelSiteInput(
      domain: 'blog.example.com',
      port: 443,
      target: 'http://127.0.0.1:3000',
      https: true,
    );
    expect((await api.createSite('caddy', input)).id, 'blog.example.com-80');
    await api.updateSite('caddy', 'blog.example.com-80', input);
    await api.deleteSite('caddy', 'blog.example.com-80');
    await api.reloadSites('caddy');
    expect(await api.siteLog('caddy'), isEmpty);
    expect(panel.requests[1].body, {
      'domain': 'blog.example.com',
      'port': 443,
      'kind': 'proxy',
      'target': 'http://127.0.0.1:3000',
      'https': true,
    });
    expect(panel.requests[2].body, panel.requests[1].body);
  });

  test('names a file in the query and never in the path', () async {
    const path = '/root/账本 & 照片.txt';
    final (:api, :panel) = _panel({
      'GET api/files': _ok({
        'path': '/root',
        'entries': [
          {'name': 'bin', 'kind': 'link', 'target': '/b', 'targetKind': 'dir'},
          {'name': 'a.txt', 'kind': 'file', 'size': 3, 'mode': '0644'},
        ],
        'truncated': true,
      }),
      'GET api/files/text': _ok({'text': 'hi', 'revision': 'r1'}),
      'PUT api/files/text': _ok({'revision': 'r2'}),
      'POST api/files/folder': (status: 201, body: null),
      'POST api/files/move': _done,
      'DELETE api/files': _done,
    });

    final folder = await api.folder('/root');
    expect([for (final entry in folder.entries) entry.isFolder], [true, false]);
    expect(folder.truncated, isTrue);
    expect((await api.textFile(path)).revision, 'r1');
    expect(await api.saveTextFile(path, text: 'yo', revision: 'r1'), 'r2');
    await api.createFolder('/root/新建');
    await api.moveFile(path, '/root/b.txt');
    await api.deleteFile(path);
    await api.deleteFile('/root/新建', recursive: true);

    final [_, text, save, create, move, delete, deleteAll] = panel.requests;
    expect(text.query, {'path': path});
    expect(save.body, {'path': path, 'text': 'yo', 'revision': 'r1'});
    expect(create.body, {'path': '/root/新建'});
    expect(move.body, {'from': path, 'to': '/root/b.txt'});
    expect(delete.query, {'path': path});
    expect(deleteAll.query, {'path': '/root/新建', 'recursive': '1'});
  });

  test('a new text file whose name is taken says so, while a file changed '
      'elsewhere stays a conflict of its content', () async {
    final (:api, panel: _) = _panel({
      'PUT api/files/text': _refused(409, 'conflict', 'revision'),
    });
    await expectLater(
      api.saveTextFile('/root/a', text: ''),
      _fails(409, 'exists'),
    );
    await expectLater(
      api.saveTextFile('/root/a', text: '', revision: 'r1'),
      _fails(409, 'revision'),
    );
  });

  test('reads who is kept out and sends only what can be set', () async {
    const answer = {
      'supported': true,
      'installed': true,
      'running': true,
      'bannedNow': 1,
      'addresses': [
        {'ip': '203.0.113.7', 'since': '2026-12-23T08:00:00Z', 'until': null},
      ],
      'days': [
        {'date': '2026-12-23', 'bans': 5},
      ],
      'settings': {
        'maxRetry': 3,
        'findTimeSec': 600,
        'banTimeSec': 3600,
        'ignore': ['198.51.100.4'],
        'port': '22',
        'editable': false,
      },
    };
    final (:api, :panel) = _panel({
      'GET api/fail2ban': _ok(answer),
      'POST api/fail2ban/unban': _done,
      'PUT api/fail2ban/settings': _ok(answer),
    });
    final fail2ban = await api.fail2ban();
    expect(fail2ban.addresses.single.until, isNull);
    expect(fail2ban.settings.editable, isFalse);
    await api.unbanAddress('203.0.113.7');
    await api.updateFail2ban(fail2ban.settings);
    expect(panel.requests[1].body, {'ip': '203.0.113.7'});
    expect(panel.requests[2].body, {
      'maxRetry': 3,
      'findTimeSec': 600,
      'banTimeSec': 3600,
      'ignore': ['198.51.100.4'],
      'port': '22',
    });
  });

  test('keeps the server\'s own calendar beside each moment', () async {
    final (:api, panel: _) = _panel({
      'GET api/vnstat': _ok({
        'supported': true,
        'installed': true,
        'running': true,
        'interfaces': [
          {
            'name': 'eth0',
            'rx': 5,
            'tx': 6,
            'months': [
              {'at': '2026-12-01T00:00:00+09:00', 'rx': 1, 'tx': 2},
              {'at': '2026-12-01T00:00:00Z', 'rx': 1, 'tx': 2},
            ],
          },
        ],
      }),
    });
    final [tokyo, utc] = (await api.vnstat()).interfaces.single.months;
    expect(tokyo.at, DateTime.utc(2026, 11, 30, 15));
    expect(tokyo.serverTime, DateTime.utc(2026, 12));
    expect(utc.serverTime, utc.at);
  });

  test('waits for a speed test or runs one', () async {
    const listening = {
      'host': '203.0.113.10',
      'port': 5201,
      'until': '2026-12-23T08:01:00Z',
    };
    final (:api, :panel) = _panel({
      'GET api/iperf3': _ok({
        'supported': true,
        'installed': true,
        'listening': null,
      }),
      'POST api/iperf3/listen': _ok(listening),
      'DELETE api/iperf3/listen': _done,
      'POST api/iperf3/run': _ok({
        'bitsPerSecond': 941000000.5,
        'retransmits': 3,
        'samples': [
          {'second': 1, 'bitsPerSecond': 940000000},
        ],
      }),
    });
    expect((await api.iperf3()).listening, isNull);
    expect((await api.listenIperf3()).port, 5201);
    await api.stopIperf3();
    final result = await api.runIperf3('203.0.113.9', 5201, reverse: true);
    expect(result.samples.single.bitsPerSecond, 940000000.0);
    expect(panel.requests.last.body, {
      'host': '203.0.113.9',
      'port': 5201,
      'reverse': true,
    });
  });

  test('ends the very process it was shown', () async {
    final (:api, :panel) = _panel({
      'GET api/host/processes': _ok({
        'processes': [
          {
            'pid': 42,
            'started': 90211,
            'name': 'python3',
            'cpuPercent': 98.7,
            'memory': 1024,
            'role': '',
          },
        ],
      }),
      'POST api/host/processes/42/end': _done,
    });
    await api.endProcess((await api.processes()).single, force: true);
    expect(panel.requests.last.body, {'started': 90211, 'force': true});
  });

  test('opens and closes ports, and a port still needed is not taken for one '
      'in use', () async {
    final (:api, :panel) = _panel({
      'GET api/host/network': _ok({
        'firewall': {
          'backend': 'ufw',
          'ports': [
            {
              'from': 443,
              'to': 443,
              'proto': 'tcp',
              'line': '首尔',
              'locked': true,
              'lockedBy': 'line',
            },
            {'from': 9000, 'to': 9010, 'proto': ''},
          ],
        },
        'boost': {'supported': true, 'on': true, 'congestion': 'bbr'},
      }),
      'POST api/host/firewall': _done,
      'DELETE api/host/firewall/tcp/443': _refused(409, 'conflict', 'port'),
      'DELETE api/host/firewall/any/9000-9010': _done,
      'PUT api/host/boost': _ok({'supported': true, 'on': false}),
    });
    final network = await api.hostNetwork();
    expect(network.boost.congestion, 'bbr');
    await api.openPort(8080, 'udp');
    expect(panel.requests.last.body, {'port': 8080, 'proto': 'udp'});
    final [line, range] = network.firewall.ports;
    expect(line.lockedBy, 'line');
    await expectLater(api.closePort(line), _fails(409, 'lockedPort'));
    await api.closePort(range);
    expect((await api.setNetworkBoost(false)).on, isFalse);
    expect(panel.requests.last.body, {'on': false});
    panel.replies['PUT api/host/boost'] = _refused(409, 'conflict', 'state');
    await expectLater(api.setNetworkBoost(true), _fails(409, 'boost'));
  });

  test('reads the coding agents and the route graph', () async {
    final (:api, :panel) = _panel({
      'GET api/agents': _ok({
        'supported': true,
        'agents': [
          {
            'id': 'codex',
            'installed': true,
            'signedIn': null,
            'models': ['gpt-5.5-codex'],
            'commands': {'open': 'codex', 'signIn': 'codex login'},
          },
        ],
      }),
      'PUT api/agents/codex/model': _done,
      'GET api/graph/layout': _ok({
        'positions': {
          'line-3': {'x': 10, 'y': -3.5},
        },
      }),
      'PUT api/graph/layout': _done,
    });
    final agent = (await api.codingAgents()).agents.single;
    expect(agent.signedIn, isNull);
    expect(agent.commands.signIn, 'codex login');
    await api.setCodingAgentModel('codex', '');
    expect(panel.requests.last.body, {'model': ''});
    final layout = await api.graphLayout();
    expect(layout.positions['line-3']?.y, -3.5);
    await api.saveGraphLayout(layout);
    expect(panel.requests.last.body, {
      'positions': {
        'line-3': {'x': 10.0, 'y': -3.5},
      },
    });
  });

  group('in plain words', () {
    final zh = lookupAppLocalizations(const Locale('zh'));

    String say(int status, String code, String field, [String message = '']) =>
        userFacingErrorMessage(
          PanelException(
            status: status,
            code: code,
            field: field,
            message: message,
          ),
          zh,
        );

    test('no refusal of the software windows shows the panel\'s English', () {
      const english = 'some English';
      for (final (status, code, field) in const [
        (409, 'conflict', 'revision'),
        (409, 'conflict', 'exists'),
        (409, 'conflict', 'notEmpty'),
        (409, 'conflict', 'space'),
        (409, 'conflict', 'state'),
        (409, 'conflict', 'host'),
        (409, 'conflict', 'job'),
        (409, 'conflict', 'port'),
        (409, 'conflict', 'lockedPort'),
        (409, 'conflict', 'boost'),
        (409, 'conflict', 'domain'),
        (403, 'forbidden', 'path'),
        (403, 'forbidden', 'denied'),
        (403, 'forbidden', 'pid'),
        (400, 'invalid', 'size'),
        (400, 'invalid', 'domain'),
        (400, 'invalid', 'https'),
        (400, 'invalid', 'target'),
      ]) {
        final said = say(status, code, field, english);
        expect(said, isNot(contains(english)), reason: field);
        expect(said, matches(RegExp(r'[一-鿿]{4}')), reason: field);
      }
      expect(say(403, 'forbidden', 'path'), isNot(say(403, 'forbidden', '')));
      expect(
        say(409, 'conflict', 'lockedPort'),
        isNot(say(409, 'conflict', 'port')),
      );
    });

    test('a port another program holds is named', () {
      for (final reason in const [
        'listen tcp4 0.0.0.0:8080: bind: address already in use',
        'Bind for 0.0.0.0:8080 failed: port is already allocated',
        'host port for 0.0.0.0:8080:172.17.0.2:80/tcp: address already in use',
        'failed to bind host port [::]:8080/tcp: address already in use',
      ]) {
        final message =
            'driver failed programming external connectivity on endpoint web '
            '(7380647147d6): $reason';
        expect(say(502, 'tool', '', message), zh.panelServerPortBusy('8080'));
      }
      expect(
        say(502, 'tool', '', 'address already in use'),
        zh.panelToolFailed('address already in use'),
      );
    });

    test('a token is not sent to fetch a fingerprint', () async {
      final (:api, panel: _) = _panel({
        'GET api/host/processes': _refused(403, 'forbidden', 'scope'),
      });
      Object? refusal;
      try {
        await api.processes();
      } on PanelException catch (e) {
        refusal = e;
      }
      expect(userFacingErrorMessage(refusal!, zh), zh.panelReadOnly);
    });

    test('what a program printed comes along', () {
      expect(say(502, 'tool', '', 'no such image'), contains('no such image'));
      expect(say(502, 'tool', ''), isNot(contains('：')));
      expect(
        say(400, 'invalid', 'config', 'unknown directive'),
        contains('unknown directive'),
      );
    });

    test('a file this device cannot read or keep', () {
      expect({
        for (final issue in PanelLocalFileIssue.values)
          userFacingErrorMessage(PanelLocalFileException(issue), zh),
      }, hasLength(PanelLocalFileIssue.values.length));
    });

    test('the audit log names every action of the software windows', () {
      for (final action in const [
        'docker.start',
        'docker.stop',
        'docker.restart',
        'docker.remove',
        'docker.image.remove',
        'docker.prune',
        'site.create',
        'site.update',
        'site.delete',
        'site.reload',
        'file.save',
        'file.upload',
        'file.download',
        'file.folder',
        'file.move',
        'file.move.fail',
        'file.delete',
        'file.delete.fail',
        'fail2ban.unban',
        'fail2ban.settings',
        'iperf3.listen',
        'iperf3.run',
        'process.end',
        'firewall.open',
        'firewall.open.fail',
        'firewall.close',
        'firewall.close.fail',
        'boost.on',
        'boost.off',
        'agent.model',
      ]) {
        expect(panelAuditActionLabel(zh, action), isNot(action));
      }
    });
  });
}
