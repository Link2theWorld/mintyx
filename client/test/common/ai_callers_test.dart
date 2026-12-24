import 'package:fl_clash/common/ai_callers.dart';
import 'package:fl_clash/common/ai_software.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

const _apps = '/Applications';

void main() {
  group('vendors', () {
    test('are told by their hosts', () {
      expect(aiVendorOf('api.anthropic.com'), AiVendor.claude);
      expect(aiVendorOf('ChatGPT.com'), AiVendor.codex);
      for (final host in [
        'cloudcode-pa.googleapis.com',
        'daily-cloudcode-pa.googleapis.com',
        'daily-cloudcode-pa.sandbox.googleapis.com',
      ]) {
        expect(aiVendorOf(host), AiVendor.antigravity, reason: host);
      }
    });

    test('are not told by a host that only looks the part', () {
      for (final host in [
        '',
        'anthropic.com',
        'api.anthropic.com.example.com',
        'www.googleapis.com',
        'notcloudcode-pa.googleapis.com.example.com',
      ]) {
        expect(aiVendorOf(host), isNull, reason: host);
      }
    });
  });

  group('programs', () {
    AiSoftware? of(String path) =>
        aiSoftwareOf(path.split(RegExp(r'[/\\]')).last, path);

    test("a vendor's own are conversations, wherever they sit", () {
      for (final path in [
        '$_apps/Claude.app/Contents/MacOS/Claude',
        '$_apps/Claude.app/Contents/Frameworks/Claude Helper.app/Contents/MacOS/Claude Helper',
        '/Users/a/Library/Application Support/Claude/claude-code/2.1.355/x/claude.app/Contents/MacOS/claude',
        '/Users/a/.local/share/claude/versions/2.1.354',
        r'C:\Users\a\.local\bin\claude.exe',
        r'C:\Users\a\.local\bin\claude.exe.old.1797061799974.32740',
        r'C:\Users\a\AppData\Local\Programs\Antigravity IDE\Antigravity IDE.exe',
        '/Users/a/Library/Application Support/com.conductor.app/bin/claude',
        '$_apps/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex',
        r'C:\Tools\codex-x86_64-pc-windows-msvc.exe',
        '$_apps/Antigravity.app/Contents/Resources/bin/language_server',
        '/Users/a/.local/bin/agy',
      ]) {
        expect(of(path), isNull, reason: path);
      }
    });

    test('a browser and this app are none', () {
      for (final path in [
        '$_apps/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/1/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper',
        '/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.Networking.xpc/Contents/MacOS/com.apple.WebKit.Networking',
        r'C:\Program Files\Google\Chrome\Application\chrome.exe',
        '$_apps/Myntra Concord.app/Contents/MacOS/Myntra Concord',
      ]) {
        expect(of(path), isNull, reason: path);
      }
    });

    test('are known by the app they belong to', () {
      final cases = {
        '$_apps/CodexBar.app/Contents/Helpers/CodexBarCLI': (
          'CodexBar',
          AiCallKind.quota,
        ),
        '$_apps/Claude Usage.app/Contents/MacOS/Claude Usage': (
          'Claude Usage',
          AiCallKind.quota,
        ),
        r'C:\Users\a\AppData\Local\CC Switch\cc-switch.exe': (
          'CC Switch',
          AiCallKind.quota,
        ),
        '$_apps/VibeProxy.app/Contents/Resources/cli-proxy-api-plus': (
          'VibeProxy',
          AiCallKind.relay,
        ),
        '/opt/homebrew/bin/cliproxyapi': ('CLIProxyAPI', AiCallKind.relay),
        '$_apps/Antigravity Tools.app/Contents/MacOS/antigravity-tools': (
          'Antigravity Tools',
          AiCallKind.relay,
        ),
        '$_apps/T3 Code (Nightly).app/Contents/MacOS/T3 Code (Nightly)': (
          'T3 Code',
          AiCallKind.coding,
        ),
        r'C:\Users\a\AppData\Local\Programs\T3 Code\T3 Code (Nightly).exe': (
          'T3 Code',
          AiCallKind.coding,
        ),
        '$_apps/Visual Studio Code.app/Contents/Frameworks/Code Helper (Plugin).app/Contents/MacOS/Code Helper (Plugin)':
            ('VS Code', AiCallKind.coding),
        r'C:\Users\a\AppData\Local\Programs\Microsoft VS Code\Code.exe': (
          'VS Code',
          AiCallKind.coding,
        ),
      };
      for (final MapEntry(key: path, value: (name, kind)) in cases.entries) {
        final software = of(path);
        expect((software?.name, software?.kind), (name, kind), reason: path);
      }
    });

    test('nobody listed still show, under their own names', () {
      final cases = {
        '$_apps/New Thing.app/Contents/Frameworks/New Thing Helper.app/Contents/MacOS/New Thing Helper':
            ('New Thing', AiCallKind.other),
        r'D:\Tools\MyTray.exe': ('MyTray', AiCallKind.other),
        '/opt/homebrew/Cellar/python@3.14/3.14.1/bin/python3.14': (
          'Python',
          AiCallKind.script,
        ),
        '/opt/homebrew/bin/node': ('Node.js', AiCallKind.script),
        '/usr/bin/curl': ('curl', AiCallKind.script),
      };
      for (final MapEntry(key: path, value: (name, kind)) in cases.entries) {
        final software = of(path);
        expect((software?.name, software?.kind), (name, kind), reason: path);
      }
      expect(aiSoftwareOf('', ''), isNull);
    });
  });

  group('meter', () {
    final start = DateTime(2026, 12, 24);
    late AiCallMeter meter;
    setUp(() => meter = AiCallMeter());

    DateTime after(int seconds) => start.add(Duration(seconds: seconds));

    bool open(
      String id,
      String app, {
      String host = 'api.anthropic.com',
      int at = 0,
      ConnectionFailure? failure,
    }) => meter.opened(
      TrackerInfo(
        id: id,
        start: after(at),
        metadata: Metadata(
          host: host,
          process: app,
          processPath: '$_apps/$app.app/Contents/MacOS/$app',
        ),
        chains: const [],
        rule: '',
        rulePayload: '',
        failure: failure,
      ),
      after(at),
    );

    bool move(String id, int upload, int at) =>
        meter.moved(id, (upload: upload, download: 0), after(at));

    test('counts a connection, and each later request on it', () {
      open('1', 'CodexBar');
      expect(move('1', 900, 1), isFalse, reason: 'the first request itself');
      expect(move('1', 1100, 5), isFalse, reason: 'still the same exchange');
      expect(move('1', 1140, 60), isFalse, reason: 'a keep-alive ping');
      expect(move('1', 1400, 300), isTrue);
      final caller = meter.recent(after(301)).single;
      expect((caller.name, caller.times), ('CodexBar', 2));
    });

    test('forgets what is older than ten minutes', () {
      open('1', 'CodexBar');
      open('2', 'CodexBar', at: 400);
      expect(meter.recent(after(500)).single.times, 2);
      expect(meter.recent(after(700)).single.times, 1);
      expect(meter.recent(after(1100)), isEmpty);
    });

    test('goes on counting a connection silent for longer than that', () {
      open('1', 'CodexBar');
      expect(meter.recent(after(1000)), isEmpty);
      expect(move('1', 500, 1001), isTrue);
      expect(meter.recent(after(1002)).single.times, 1);
      meter.closed('1');
      expect(move('1', 900, 1100), isFalse);
    });

    test('leaves out other hosts and connections that failed', () {
      expect(open('1', 'CodexBar', host: 'github.com'), isFalse);
      expect(
        open(
          '2',
          'CodexBar',
          failure: const ConnectionFailure(kind: ConnectionFailureKind.other),
        ),
        isFalse,
      );
      expect(meter.recent(start), isEmpty);
    });

    test('puts the riskiest first', () {
      open('1', 'New Thing');
      open('2', 'New Thing');
      open('3', 'CodexBar');
      open('4', 'Cockpit Tools', host: 'cloudcode-pa.googleapis.com');
      open('5', 'Quotio');
      open('6', 'Quotio');
      expect(
        [for (final it in meter.recent(start)) (it.name, it.risk)],
        [
          ('Quotio', AiRisk.danger),
          ('Cockpit Tools', AiRisk.danger),
          ('CodexBar', AiRisk.caution),
          ('New Thing', AiRisk.none),
        ],
      );
    });

    test('a workbench that leaves chats to the vendor asks for the quota', () {
      open('1', 'Orca');
      open('2', 'OpenCode');
      expect(
        {for (final it in meter.recent(start)) it.name: it.kind},
        {'Orca': AiCallKind.quota, 'OpenCode': AiCallKind.coding},
      );
    });
  });
}
