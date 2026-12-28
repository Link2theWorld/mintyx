import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/mintyx_deploy_scripts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Uint8List _elfHeader({required int machine, int elfClass = 2, int endian = 1}) {
  final bytes = Uint8List(64);
  bytes[0] = 0x7f;
  bytes[1] = 0x45;
  bytes[2] = 0x4c;
  bytes[3] = 0x46;
  bytes[4] = elfClass;
  bytes[5] = endian;
  bytes[6] = 1;
  final view = ByteData.sublistView(bytes);
  view.setUint16(16, 2, endian == 1 ? Endian.little : Endian.big);
  view.setUint16(18, machine, endian == 1 ? Endian.little : Endian.big);
  return bytes;
}

const _ownXray =
    '#!/bin/sh\necho "Xray $mintyxXrayVersion (Xray, Penetrates Everything.) '
    '676eaf6-mintyx1 (go1.27.4 linux/amd64)"\n';
const _officialXray =
    '#!/bin/sh\necho "Xray $mintyxXrayVersion (Xray, Penetrates Everything.) '
    '676eaf6 (go1.27.3 linux/amd64)"\n';

const _curlStub = r'''
#!/bin/sh
while [ $# -gt 0 ]; do
  case "$1" in
    -o) dest=$2; shift ;;
    http*) url=$1 ;;
  esac
  shift
done
echo "$url" >> "$STUB/requests"
cp "$STUB/release/${url##*/}" "$dest"
''';

final _noUnzip =
    Platform.isWindows ||
    Process.runSync('/bin/sh', ['-c', 'command -v unzip']).exitCode != 0;

String _sha256Of(List<int> bytes) => sha256.convert(bytes).toString();

/// A directory to install Xray into, and the downloads a stand-in `curl` serves
/// by the last path element of the URL.
class _XrayInstall {
  _XrayInstall._(this._root);

  final Directory _root;
  late String xrayPinned;
  late String geoPinned;

  String get _dir => p.join(_root.path, 'lib', 'mintyx');

  bool get created => Directory(_dir).existsSync();

  File get xray => File(p.join(_dir, 'xray'));

  File _asset(String name) => File(p.join(_root.path, 'release', name));

  static Future<_XrayInstall> create() async {
    final root = await Directory.systemTemp.createTemp('mintyx_xray_');
    addTearDown(() => root.delete(recursive: true));
    final install = _XrayInstall._(root);
    await File(p.join(root.path, 'curl')).writeAsString(_curlStub.trimLeft());
    await Process.run('chmod', ['755', p.join(root.path, 'curl')]);
    await Directory(p.join(root.path, 'release')).create();
    final zip = Archive();
    for (final MapEntry(:key, :value) in {
      'xray': _officialXray,
      'geoip.dat': 'geoip',
      'geosite.dat': 'geosite',
      'README.md': 'readme',
    }.entries) {
      zip.addFile(ArchiveFile.string(key, value));
    }
    install
      ..serveXray(_ownXray)
      ..serveGeo(ZipEncoder().encodeBytes(zip));
    install
        ._asset('${mintyxGeoAsset.name}.dgst')
        .writeAsStringSync(
          'MD5= 17349769d85d6d0c5043b25c30da9673\n'
          'SHA2-256= ${install.geoPinned}\n'
          'SHA2-512= 9eb4e81887342a1a01de651bf31e8496817640c7e70c9f1b\n',
        );
    return install;
  }

  void serveXray(String content) {
    _asset(mintyxXrayAssets['amd64']!.name).writeAsStringSync(content);
    xrayPinned = _sha256Of(utf8.encode(content));
  }

  void serveGeo(List<int> zip) {
    _asset(mintyxGeoAsset.name).writeAsBytesSync(zip);
    geoPinned = _sha256Of(zip);
  }

  List<int> get servedGeo => _asset(mintyxGeoAsset.name).readAsBytesSync();

  void put(Map<String, String> files) {
    Directory(_dir).createSync(recursive: true);
    files.forEach((name, content) {
      File(p.join(_dir, name)).writeAsStringSync(content);
    });
  }

  void remove(String name) => File(p.join(_dir, name)).deleteSync();

  Map<String, String> get files => {
    for (final file in Directory(_dir).listSync().cast<File>())
      p.basename(file.path): file.readAsStringSync(),
  };

  List<String> get downloads {
    final requests = File(p.join(_root.path, 'requests'));
    return requests.existsSync() ? requests.readAsLinesSync() : const [];
  }

  Future<({int exitCode, Map<String, String> values})> run({
    bool updateGeo = false,
  }) async {
    final process = await Process.start(
      '/bin/sh',
      ['-s'],
      environment: {
        'PATH': '${_root.path}:${Platform.environment['PATH']}',
        'STUB': _root.path,
      },
    );
    process.stdin.write(
      MintyxScript(
        name: 'xray-install',
        body: mintyxXrayInstallBody,
        vars: [
          ('DIR', _dir),
          ('BASE', mintyxXrayReleaseBase),
          ('TAG', mintyxXrayTag),
          ('ASSET', mintyxXrayAssets['amd64']!.name),
          ('PINNED', xrayPinned),
          ('GEO_BASE', mintyxGeoReleaseBase),
          ('VERSION', mintyxXrayVersion),
          ('GEO_ASSET', mintyxGeoAsset.name),
          ('GEO_PINNED', geoPinned),
          ('UPDATE_GEO', updateGeo ? '1' : '0'),
        ],
      ).render(),
    );
    await process.stdin.close();
    unawaited(process.stderr.drain<void>());
    final stdout = await utf8.decoder.bind(process.stdout).join();
    return (
      exitCode: await process.exitCode,
      values: MintyxCommandOutput(stdout: stdout, stderr: '').values,
    );
  }
}

void main() {
  group('MintyxScript and MintyxCommandOutput', () {
    test('quotes shell variables safely and renders script header', () {
      const script = MintyxScript(
        name: 'quote-check',
        vars: [('PLAIN', '/var/lib/mintyx'), ('TRICKY', "a'b \$HOME `id`")],
        body: '\n\necho "\$PLAIN:\$TRICKY"',
      );
      final rendered = script.render();
      expect(
        rendered,
        '# mintyx:quote-check\n'
        'set -eu\n'
        "PLAIN='/var/lib/mintyx'\n"
        r"TRICKY='a'\''b $HOME `id`'"
        '\n'
        'echo "\$PLAIN:\$TRICKY"\n',
      );
    });

    test('parses key=value stdout lines and tails stdout/stderr', () {
      const out = MintyxCommandOutput(
        stdout:
            'noise line\n'
            'os=Linux\n'
            'token_json={"id":7,"token":"mtx_abcdefghijklmnop"}\n'
            '=ignored\n',
        stderr: 'l1\nl2\nl3\nl4\n',
      );
      expect(out.values, {
        'os': 'Linux',
        'token_json': '{"id":7,"token":"mtx_abcdefghijklmnop"}',
      });
      expect(out.lastStderrLines(2), 'l3\nl4');
      expect(out.lastStdoutLines(1), '=ignored');
    });
  });

  group('Validators and unit generation', () {
    test('generates systemd unit with optional geoDir and literal MAINPID', () {
      final defaultUnit = mintyxUnitFor();
      expect(
        defaultUnit,
        contains(
          'ExecStart=/usr/local/bin/mintyx -data /var/lib/mintyx '
          '-listen 127.0.0.1:8088 -xray /usr/local/lib/mintyx/xray\n',
        ),
      );
      expect(defaultUnit, contains(r'ExecReload=/bin/kill -HUP $MAINPID'));
      expect(defaultUnit, contains('KillMode=mixed'));

      final customGeoUnit = mintyxUnitFor('/opt/geodata');
      expect(customGeoUnit, contains(' -geo-dir /opt/geodata\n'));
    });

    test('maps uname machine strings to Go architectures', () {
      expect(mintyxGoArch('x86_64'), 'amd64');
      expect(mintyxGoArch('amd64'), 'amd64');
      expect(mintyxGoArch('aarch64'), 'arm64');
      expect(mintyxGoArch('arm64'), 'arm64');
      expect(mintyxGoArch('armv7l'), isNull);
      expect(mintyxGoArch('riscv64'), isNull);
    });

    test('validates geo directories and Let\'s Encrypt domains', () {
      expect(isValidMintyxGeoDir('/usr/local/share/xray'), isTrue);
      expect(isValidMintyxGeoDir('/opt/geo_1-2.d'), isTrue);
      for (final bad in [
        '',
        '/',
        'relative/path',
        '/opt//geo',
        '/opt/../etc',
        '/opt/geo/..',
        '/opt/with space',
        r'/opt/$HOME',
      ]) {
        expect(isValidMintyxGeoDir(bad), isFalse, reason: bad);
      }

      expect(isValidMintyxDomain('naive.example.com'), isTrue);
      expect(isValidMintyxDomain('a-1.b-2.co'), isTrue);
      for (final bad in [
        '',
        'localhost',
        '203.0.113.7',
        '2001:db8::1',
        '123.456',
        '-bad.example.com',
        'bad-.example.com',
        'https://naive.example.com',
        'naive.example.com:443',
        'UPPER.example.com',
      ]) {
        expect(isValidMintyxDomain(bad), isFalse, reason: bad);
      }
    });
  });

  group('ELF, SHA256SUMS, and release URL helpers', () {
    test('detects x86_64, arm64, unsupported ELF, and non-ELF headers', () {
      final x64 = inspectElfHeader(_elfHeader(machine: 62));
      expect(x64.status, MintyxElfInspectStatus.amd64);
      expect(x64.arch, 'amd64');

      final arm64 = inspectElfHeader(_elfHeader(machine: 183));
      expect(arm64.status, MintyxElfInspectStatus.arm64);
      expect(arm64.arch, 'arm64');

      final bigEndianArm64 = inspectElfHeader(
        _elfHeader(machine: 183, endian: 2),
      );
      expect(bigEndianArm64.status, MintyxElfInspectStatus.arm64);

      final riscv = inspectElfHeader(_elfHeader(machine: 243));
      expect(riscv.status, MintyxElfInspectStatus.unsupportedMachine);
      expect(riscv.arch, isNull);
      expect(riscv.machine, 243);

      expect(
        inspectElfHeader(utf8.encode('not an elf binary at all')).status,
        MintyxElfInspectStatus.notElf,
      );
      expect(
        inspectElfHeader(const [0x7f, 0x45, 0x4c, 0x46]).status,
        MintyxElfInspectStatus.notElf,
      );
    });

    test('parses SHA256SUMS.txt entries across standard formats', () {
      const amd64Sum =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      const arm64Sum =
          'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';
      final content = [
        '# Release checksums',
        '${amd64Sum.toUpperCase()}  mintyx-linux-amd64',
        '$arm64Sum *./mintyx-linux-arm64',
      ].join('\r\n');

      expect(parseSha256SumsForAsset(content, 'mintyx-linux-amd64'), amd64Sum);
      expect(parseSha256SumsForAsset(content, 'mintyx-linux-arm64'), arm64Sum);
      expect(parseSha256SumsForAsset(content, 'mintyx-linux-386'), isNull);
    });

    test('the tags of the own builds name the versions they are of', () {
      expect(mintyxXrayTag, startsWith('xray-v$mintyxXrayVersion-'));
      expect(
        mintyxCaddyNaiveTag,
        startsWith('caddy-naive-v$mintyxCaddyNaiveVersion-'),
      );
    });

    test('builds release asset URLs for pinned tags and rejects unpinned', () {
      const base = 'https://github.com/Link2theWorld/mintyx/releases/download/';
      expect(
        mintyxReleaseAssetUrl(
          releaseBase: base,
          releaseTag: 'v1.0.0',
          assetName: 'mintyx-linux-amd64',
        ),
        'https://github.com/Link2theWorld/mintyx/releases/download/v1.0.0/mintyx-linux-amd64',
      );
      for (final badTag in ['', '   ', 'latest', ' latest ']) {
        expect(
          () => mintyxReleaseAssetUrl(
            releaseBase: base,
            releaseTag: badTag,
            assetName: 'mintyx-linux-amd64',
          ),
          throwsArgumentError,
          reason: 'tag=$badTag',
        );
      }
    });

    test(
      'mintyxPanelDownloadBody never fetches SUMS_URL and requires PINNED',
      () async {
        expect(mintyxPanelDownloadBody, isNot(contains('SUMS_URL')));
        expect(mintyxPanelDownloadBody, isNot(contains('SHA256SUMS.txt')));

        if (Platform.isWindows) {
          return;
        }
        final tempDir = await Directory.systemTemp.createTemp(
          'mintyx_panel_dl_',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final dest = p.join(tempDir.path, 'mintyx');

        for (final badPinned in [
          '',
          'abc',
          'A' * 64,
          'g' * 64,
          '0' * 63,
          '0' * 65,
        ]) {
          final proc = await Process.start('/bin/sh', ['-s']);
          proc.stdin.write(
            MintyxScript(
              name: 'panel-download',
              body: mintyxPanelDownloadBody,
              vars: [
                ('DEST', dest),
                ('ASSET_URL', 'https://example.invalid/mintyx-linux-amd64'),
                ('PINNED', badPinned),
              ],
            ).render(),
          );
          await proc.stdin.close();
          final out = await utf8.decoder.bind(proc.stdout).join();
          expect(await proc.exitCode, 15, reason: 'PINNED=$badPinned');
          expect(
            MintyxCommandOutput(stdout: out, stderr: '').values['problem'],
            'no-checksum',
            reason: 'PINNED=$badPinned',
          );
        }
      },
    );
  });

  group('Panel info and authorized_keys formatting', () {
    test('parses systemd ExecStart and /proc cmdline with wildcard hosts', () {
      final fromExec = parseMintyxPanelInfo(
        execLine:
            '-/opt/mintyx/bin/mintyx -data "/srv/mintyx data" '
            '-listen=0.0.0.0:9088',
        cmdline: '',
      );
      expect(fromExec.binary, '/opt/mintyx/bin/mintyx');
      expect(fromExec.dataDir, '/srv/mintyx data');
      expect(fromExec.listenAddr, '127.0.0.1:9088');
      expect(fromExec.hasTls, isFalse);

      final fromCmdline = parseMintyxPanelInfo(
        execLine: '/usr/local/bin/mintyx -listen 127.0.0.1:8088',
        cmdline: [
          '/custom/mintyx',
          '-data',
          '/custom/data',
          '-listen',
          '[::]:8444',
          '-tls-cert',
          '/etc/ssl/panel.pem',
          '',
        ].join('\x1f'),
      );
      expect(fromCmdline.binary, '/custom/mintyx');
      expect(fromCmdline.dataDir, '/custom/data');
      expect(fromCmdline.listenAddr, '[::1]:8444');
      expect(fromCmdline.hasTls, isTrue);
    });

    test('formats restricted authorized_keys line with sanitized comment', () {
      final line = formatMintyxAuthorizedKeyLine(
        panelAddr: '0.0.0.0:8088',
        publicKeyAuthorized: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITestKey',
        displayName: 'Tokyo\nNode\t#1',
        now: DateTime.utc(2026, 12, 18, 9, 30),
      );
      expect(
        line,
        'restrict,port-forwarding,permitopen="127.0.0.1:8088" '
        'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITestKey '
        'myntra Tokyo Node #1 2026-12-18',
      );
      expect(sanitizeMintyxKeyCommentName('  \n\t '), 'server');
    });
  });

  group('POSIX sh script execution', () {
    test('passwd_field reads /etc/passwd where getent is missing', () async {
      if (Platform.isWindows) {
        return;
      }
      final bin = await Directory.systemTemp.createTemp('mintyx_passwd_');
      addTearDown(() => bin.delete(recursive: true));
      for (final tool in ['awk', 'cut']) {
        final found = await Process.run('/bin/sh', ['-c', 'command -v $tool']);
        await Link(
          p.join(bin.path, tool),
        ).create((found.stdout as String).trim());
      }
      final result = await Process.run(
        '/bin/sh',
        ['-c', '${mintyxPasswdFieldFunction}passwd_field root 3'],
        environment: {'PATH': bin.path},
      );
      expect(result.stdout, '0\n');
    });

    test(
      'install-file, file-sha256, setup-key, and reset-password run under /bin/sh',
      () async {
        if (Platform.isWindows) {
          return;
        }
        final tempDir = await Directory.systemTemp.createTemp(
          'mintyx_sh_test_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final srcFile = File(p.join(tempDir.path, 'upload.tmp'));
        final destFile = File(p.join(tempDir.path, 'bin', 'mintyx'));
        const payloadText =
            '#!/bin/sh\necho "username: admin"\necho "password: secret_pw"\n';
        await srcFile.writeAsString(payloadText);
        final digest = sha256.convert(utf8.encode(payloadText)).toString();

        final installProc = await Process.start('/bin/sh', ['-s']);
        installProc.stdin.write(
          MintyxScript(
            name: 'install-file',
            body: mintyxInstallFileBody,
            vars: [
              ('SRC', srcFile.path),
              ('DEST', destFile.path),
              ('SHA256', digest),
              ('MODE', '0755'),
            ],
          ).render(),
        );
        await installProc.stdin.close();
        expect(await installProc.exitCode, 0);
        expect(await srcFile.exists(), isFalse);
        expect(await destFile.exists(), isTrue);

        final shaProc = await Process.start('/bin/sh', ['-s']);
        shaProc.stdin.write(
          MintyxScript(
            name: 'file-sha256',
            body: mintyxFileSha256Body,
            vars: [('FILE', destFile.path)],
          ).render(),
        );
        await shaProc.stdin.close();
        final shaStdout = await utf8.decoder.bind(shaProc.stdout).join();
        expect(await shaProc.exitCode, 0);
        expect(
          MintyxCommandOutput(stdout: shaStdout, stderr: '').values['sha256'],
          digest,
        );

        final dataDir = Directory(p.join(tempDir.path, 'data'));
        await dataDir.create();
        await File(
          p.join(dataDir.path, 'setup-key'),
        ).writeAsString('setup_123\n');
        await File(p.join(dataDir.path, 'mintyx.db')).writeAsString('sqlite');

        final keyProc = await Process.start('/bin/sh', ['-s']);
        keyProc.stdin.write(
          MintyxScript(
            name: 'setup-key',
            body: mintyxSetupKeyBody,
            vars: [('DATA', dataDir.path)],
          ).render(),
        );
        await keyProc.stdin.close();
        final keyStdout = await utf8.decoder.bind(keyProc.stdout).join();
        expect(await keyProc.exitCode, 0);
        expect(
          MintyxCommandOutput(stdout: keyStdout, stderr: '').values['key'],
          'setup_123',
        );

        final resetProc = await Process.start('/bin/sh', ['-s']);
        resetProc.stdin.write(
          MintyxScript(
            name: 'reset-password',
            body: mintyxResetPasswordBody,
            vars: [
              ('BIN', destFile.path),
              ('DATA', dataDir.path),
              ('DISABLE_TOTP', '0'),
            ],
          ).render(),
        );
        await resetProc.stdin.close();
        final resetStdout = await utf8.decoder.bind(resetProc.stdout).join();
        expect(await resetProc.exitCode, 0);
        final resetValues = MintyxCommandOutput(
          stdout: resetStdout,
          stderr: '',
        ).values;
        expect(resetValues['user'], 'admin');
        expect(resetValues['password'], 'secret_pw');
        expect(resetValues['totp_disabled'], '0');
      },
    );
  });

  group('xray-install', skip: _noUnzip ? 'needs /bin/sh and unzip' : false, () {
    const ownXray = '$mintyxXrayReleaseBase/$mintyxXrayTag/xray-linux-amd64';
    const geoZip =
        '$mintyxGeoReleaseBase/v$mintyxXrayVersion/Xray-linux-64.zip';
    const ownGeo = {'geoip.dat': 'own geoip', 'geosite.dat': 'own geosite'};

    test('installs verified downloads, then leaves them alone', () async {
      final server = await _XrayInstall.create();
      final first = await server.run();
      expect(first.exitCode, 0);
      expect(first.values, {'xray': 'installed', 'geo': 'installed'});
      expect(server.files, {
        'xray': _ownXray,
        'geoip.dat': 'geoip',
        'geosite.dat': 'geosite',
      });
      expect(server.xray.statSync().modeString(), 'rwxr-xr-x');
      final downloads = [ownXray, geoZip, '$geoZip.dgst'];
      expect(server.downloads, downloads);

      final again = await server.run();
      expect(again.exitCode, 0);
      expect(again.values, {'xray': 'present', 'geo': 'kept'});
      expect(server.downloads, downloads);
    });

    test(
      'replaces another build of the same version and keeps the geo files already there',
      () async {
        final server = await _XrayInstall.create();
        server.put({'xray': _officialXray, ...ownGeo});
        final result = await server.run();
        expect(result.exitCode, 0);
        expect(result.values, {'xray': 'updated', 'geo': 'kept'});
        expect(server.files, {'xray': _ownXray, ...ownGeo});
        expect(server.downloads, [ownXray]);
      },
    );

    test(
      'UPDATE_GEO replaces the geo files and leaves a current Xray alone',
      () async {
        final server = await _XrayInstall.create();
        server.put({'xray': _ownXray, ...ownGeo});
        final result = await server.run(updateGeo: true);
        expect(result.exitCode, 0);
        expect(result.values, {'xray': 'present', 'geo': 'updated'});
        expect(server.files, {
          'xray': _ownXray,
          'geoip.dat': 'geoip',
          'geosite.dat': 'geosite',
        });
        expect(server.downloads, [geoZip, '$geoZip.dgst']);

        final again = await server.run(updateGeo: true);
        expect(again.values, {'xray': 'present', 'geo': 'kept'});
      },
    );

    test('puts back a missing geo file without touching the other', () async {
      final server = await _XrayInstall.create();
      server
        ..put({'xray': _ownXray, ...ownGeo})
        ..remove('geosite.dat');
      final result = await server.run();
      expect(result.exitCode, 0);
      expect(result.values['xray'], 'present');
      expect(server.files, {
        'xray': _ownXray,
        'geoip.dat': 'own geoip',
        'geosite.dat': 'geosite',
      });
    });

    test('keeps the old Xray when the new one does not run', () async {
      final server = await _XrayInstall.create();
      server
        ..put({'xray': _officialXray, ...ownGeo})
        ..serveXray('#!/bin/sh\nexit 1\n');
      final result = await server.run();
      expect(result.exitCode, 14);
      expect(result.values['problem'], 'not-runnable');
      expect(server.files, {'xray': _officialXray, ...ownGeo});
    });

    for (final (name, spoil) in <(String, void Function(_XrayInstall))>[
      (
        'an Xray that differs from the pinned digest',
        (server) => server.xrayPinned = '0' * 64,
      ),
      (
        'a zip that differs from the pinned digest',
        (server) => server.geoPinned = '0' * 64,
      ),
      (
        'a zip that differs from the published digest',
        (server) => server.serveGeo([...server.servedGeo, 0]),
      ),
    ]) {
      test('refuses $name', () async {
        final server = await _XrayInstall.create();
        spoil(server);
        final result = await server.run();
        expect(result.exitCode, 12);
        expect(result.values['problem'], 'digest');
        expect(server.created, isFalse);
      });
    }
  });

  group('restart', skip: Platform.isWindows ? 'needs /bin/sh' : false, () {
    const panel = mintyxPanelBinaryPath;
    const xray = '$mintyxXrayDir/xray';
    for (final (script, body) in const [
      ('service', mintyxServiceBody),
      ('upgrade-restart', mintyxUpgradeRestartBody),
    ]) {
      for (final (replaced, panelExe, xrayExe) in const [
        ('nothing', panel, xray),
        ('the panel', '$panel (deleted)', xray),
        ('Xray', panel, '$xray (deleted)'),
      ]) {
        test('$script after an earlier run replaced $replaced', () async {
          final root = await Directory.systemTemp.createTemp('mintyx_restart_');
          addTearDown(() => root.delete(recursive: true));
          final proc = p.join(root.path, 'proc');
          for (final (pid, exe) in [('4242', panelExe), ('4250', xrayExe)]) {
            await Link(p.join(proc, pid, 'exe')).create(exe, recursive: true);
          }
          final unit = File(p.join(root.path, 'mintyx.service'));
          await unit.writeAsString('unit\n');
          final systemctl = File(p.join(root.path, 'systemctl'));
          await systemctl.writeAsString('#!/bin/sh\necho MainPID=4242\n');
          await Process.run('chmod', ['755', systemctl.path]);

          final result = await Process.run(
            '/bin/sh',
            [
              '-c',
              MintyxScript(
                name: script,
                body: body,
                vars: [
                  ('DATA', p.join(root.path, 'data')),
                  ('UNIT_PATH', unit.path),
                  ('UNIT', 'unit'),
                  ('RESTART', '0'),
                  ('BIN', panel),
                  ('LIB', mintyxXrayDir),
                  ('PROC', proc),
                ],
              ).render(),
            ],
            environment: {
              'PATH': '${root.path}:${Platform.environment['PATH']}',
            },
          );
          expect(result.exitCode, 0, reason: '${result.stderr}');
          expect(
            result.stdout,
            contains(
              replaced == 'nothing' ? 'service=started' : 'service=restarted',
            ),
          );
        });
      }
    }
  });
}
