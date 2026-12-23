import 'dart:ui';

import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/software/sites_address.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l = lookupAppLocalizations(const Locale('zh'));

  test('punycode goes there and back', () {
    // The first three are samples of RFC 3492, section 7.1.
    const samples = {
      '他们为什么不说中文': 'ihqwcrb4cv8a8dqg056pqjye',
      'なぜみんな日本語を話してくれないのか': 'n8jok5ay5dzabd5bym9f0cm5685rrjetr6pdxa',
      '3年b組金八先生': '3b-ww4c5e180e575a65lsy2b',
      '博客': '9krq6q',
      'bücher': 'bcher-kva',
      'ü': 'tda',
    };
    for (final MapEntry(key: text, value: code) in samples.entries) {
      expect(punycodeEncode(text), code);
      expect(punycodeDecode(code), text);
    }
  });

  test('what is no punycode decodes to nothing', () {
    expect(punycodeDecode('9krq6'), isNull);
    expect(punycodeDecode('9k_q6q'), isNull);
    expect(punycodeDecode('99999999999999999999'), isNull);
  });

  test('a domain comes out as the panel takes it', () {
    const domains = {
      ' Blog.Example.com. ': 'blog.example.com',
      'https://blog.example.com/posts?p=1': 'blog.example.com',
      '博客.例子.中国': 'xn--9krq6q.xn--fsqu00a.xn--fiqs8s',
      'blog。example。com': 'blog.example.com',
      'ｂｌｏｇ．example.com': 'blog.example.com',
      'xn--9krq6q.com': 'xn--9krq6q.com',
      '203.0.113.7': '203.0.113.7',
    };
    for (final MapEntry(key: text, value: domain) in domains.entries) {
      expect(parsePanelSiteDomain(text), domain, reason: text);
    }
    for (final text in [
      '',
      '*.example.com',
      'my blog.com',
      '博客，网盘.com',
      'blog..com',
      '-blog.com',
      'blog.example.com:8080',
      '203.0.113.700',
      '1.2.3',
      '${'a' * 64}.com',
      '${'博' * 60}.com',
      List.filled(60, 'abcd').join('.'),
    ]) {
      expect(parsePanelSiteDomain(text), isNull, reason: text);
    }
    expect(panelSiteDomainText('xn--9krq6q.xn--fsqu00a.com'), '博客.例子.com');
    expect(panelSiteDomainText('xn--!.com'), 'xn--!.com');
  });

  test('an upstream is completed from as little as a port', () {
    const upstreams = {
      '3000': 'http://127.0.0.1:3000',
      ':3000': 'http://127.0.0.1:3000',
      '３０００': 'http://127.0.0.1:3000',
      'localhost:3000': 'http://localhost:3000',
      '192.168.1.8': 'http://192.168.1.8:80',
      'https://nas.lan/': 'https://nas.lan:443',
      'HTTP://NAS:5000': 'http://nas:5000',
      '[::1]:3000': 'http://[::1]:3000',
    };
    for (final MapEntry(key: text, value: upstream) in upstreams.entries) {
      expect(parsePanelSiteUpstream(text), upstream, reason: text);
    }
    for (final text in [
      '',
      '0',
      '70000',
      'ftp://nas:21',
      'http://nas:5000/app',
      '127.0.0.300:80',
      '[::g]:80',
      'my nas:80',
    ]) {
      expect(parsePanelSiteUpstream(text), isNull, reason: text);
    }
  });

  test('only a full path is a folder', () {
    expect(parsePanelSiteFolder(' /var/www//blog/ '), '/var/www/blog');
    expect(parsePanelSiteFolder('var/www'), isNull);
    expect(parsePanelSiteFolder(''), isNull);
  });

  test('a site says where its content comes from', () {
    String? source(String kind, String target) =>
        panelSiteSource(l, kind, target);
    expect(source('proxy', 'http://127.0.0.1:3000'), '转到本机 3000 端口');
    expect(source('proxy', 'http://localhost'), '转到本机 80 端口');
    expect(source('proxy', 'https://[::1]:8443'), '转到本机 8443 端口');
    expect(source('proxy', 'http://192.168.1.8:3000'), '转到 192.168.1.8:3000');
    expect(source('proxy', 'http://backend'), '转到 backend');
    expect(
      source('proxy', 'http://unix:/run/app.sock'),
      '转到 unix:/run/app.sock',
    );
    expect(source('static', '/var/www/blog'), '显示 /var/www/blog 里的网页');
    expect(source('other', ''), isNull);
  });

  test('a site opens at the port and name visitors use', () {
    String? url(PanelSite site) => site.urlOn('203.0.113.7')?.toString();
    const blog = PanelSite(domains: ['blog.example.com'], ports: [80]);
    expect(url(blog), 'http://blog.example.com');
    expect(
      url(blog.copyWith(https: true, ports: [80, 443])),
      'https://blog.example.com',
    );
    expect(
      url(blog.copyWith(https: true, ports: [80, 8443])),
      'https://blog.example.com:8443',
    );
    expect(url(blog.copyWith(domains: ['_'])), 'http://203.0.113.7');
    expect(
      url(blog.copyWith(domains: [], ports: [8080])),
      'http://203.0.113.7:8080',
    );
    expect(url(blog.copyWith(domains: ['*.example.com'])), isNull);
    expect(url(blog.copyWith(domains: ['localhost'])), isNull);
  });

  group('a refusal names what stands in the way', () {
    String refusal(
      String field,
      String message, {
      String code = 'conflict',
      PanelSiteInput site = const PanelSiteInput(),
    }) => panelSiteRefusal(
      l,
      PanelException(status: 409, code: code, field: field, message: message),
      server: 'caddy',
      site: site,
    );
    const secure = PanelSiteInput(port: 443, https: true);

    test('a line on 443 leads to 8443', () {
      expect(
        refusal('port', 'port 443/tcp belongs to the line "东京"', site: secure),
        '${l.panelSitePortLine(443, '东京')}${l.panelSitePort8443}',
      );
      expect(
        refusal('port', r'port 443/udp belongs to the line "a \"b\" \\ c"'),
        startsWith(l.panelSitePortLine(443, r'a "b" \ c')),
      );
    });

    test('a program goes by its name', () {
      expect(
        refusal('port', 'port 80/tcp is in use by nginx (nginx.service)'),
        '${l.panelSitePortProgram(80, 'Nginx')}${l.panelSitePortChange}',
      );
      expect(
        refusal('port', 'port 8080/tcp is in use by docker-proxy'),
        startsWith(l.panelSitePortProgram(8080, 'Docker')),
      );
      expect(
        refusal('port', 'caddy itself passes port 9000/tcp on to another one'),
        startsWith(l.panelSitePortProgram(9000, 'Caddy')),
      );
      expect(
        refusal(
          'port',
          'port 80/tcp is in use by a program the panel cannot see',
        ),
        l.panelPortTaken,
      );
    });

    test('encryption needs port 80 too', () {
      expect(
        refusal('port', 'port 80/tcp is in use by nginx', site: secure),
        l.panelSiteHttpsNeeds80('Nginx'),
      );
    });

    test('an encrypted and a plain site cannot share a port', () {
      expect(
        refusal(
          'port',
          'another site of caddy uses port 8080 the other way, one with HTTPS '
              'and one without',
        ),
        startsWith(l.panelSitePortMixed(8080)),
      );
    });

    test('a folder is missing, closed or private', () {
      const folder = PanelSiteInput(kind: 'static', target: '/srv/a');
      String target(String message) =>
          refusal('target', message, code: 'invalid', site: folder);
      expect(target('no such directory'), l.panelSiteFolderMissing);
      expect(
        target(
          'caddy, which runs as the account caddy, may not open this directory',
        ),
        l.panelSiteFolderDenied('Caddy'),
      );
      expect(
        target(
          'not a directory for a web site: it holds, or may hold, what '
          'visitors must not see',
        ),
        l.panelSiteFolderPrivate,
      );
      expect(target('something new'), l.panelSiteTargetInvalid);
    });
  });

  test('visits are counted by how they were answered', () {
    final visits = countPanelSiteVisits([
      '198.51.100.24 - - [23/Dec/2026:07:58:12 -0800] "GET / HTTP/1.1" 200 18342',
      '198.51.100.24 - - [23/Dec/2026:07:58:12 -0800] "GET /a HTTP/1.1" 301 169 "-" "curl/8"',
      '198.51.100.24 - - [23/Dec/2026:07:58:13 -0800] "GET /x HTTP/1.1" 404 146',
      '198.51.100.24 - - [23/Dec/2026:07:58:13 -0800] "GET /y HTTP/1.1" 502 -',
      '2026/12/23 07:58:12 [error] 812#812: *1 open() "/var/www/x" failed',
    ]);
    expect(visits, (opened: 1, moved: 1, missing: 1, failed: 1));
  });
}
