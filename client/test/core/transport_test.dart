import 'dart:io';

import 'package:fl_clash/common/constant.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _groupOrOtherAccess = 0x3f;

bool _isPrivate(String directory) =>
    FileStat.statSync(directory).mode & _groupOrOtherAccess == 0;

void main() {
  test('Windows Core pipe uses a 128-bit random suffix', () {
    const prefix = r'\\.\pipe\MyntraCore_';
    expect(windowsPipeName, startsWith(prefix));
    expect(
      windowsPipeName.substring(prefix.length),
      matches(RegExp(r'^[0-9a-f]{32}$')),
    );
  });

  group('Unix Core socket', skip: Platform.isWindows, () {
    test('uses a 128-bit random name', () {
      expect(
        p.basename(unixSocketPath),
        matches(RegExp(r'^MyntraSocket_[0-9a-f]{32}\.sock$')),
      );
    });

    test('sits in a folder no other account can enter', () {
      final folder = p.dirname(unixSocketPath);

      expect(folder, isNot('/tmp'));
      expect(_isPrivate(folder), isTrue);
    });
  });

  group('coreSocketPath', skip: Platform.isWindows, () {
    late Directory scratch;

    setUp(() => scratch = Directory('/tmp').createTempSync('socket'));

    tearDown(() => scratch.deleteSync(recursive: true));

    List<String> madeFolders() =>
        scratch.listSync().map((entry) => entry.path).toList();

    test('uses the account folder the platform names', () {
      final account = scratch.createTempSync('account');

      final path = coreSocketPath(account.path, fallbackParent: scratch.path);

      expect(p.dirname(path), account.path);
      expect(madeFolders(), [account.path]);
    });

    test('makes a private folder when the named one is shared', () {
      final shared = Directory(p.join(scratch.path, 'shared'))..createSync();
      Process.runSync('chmod', ['755', shared.path]);

      final path = coreSocketPath(shared.path, fallbackParent: scratch.path);

      final folder = p.dirname(path);
      expect(p.dirname(folder), scratch.path);
      expect(folder, isNot(shared.path));
      expect(_isPrivate(folder), isTrue);
    });

    test('makes a private folder when the platform names none', () {
      final path = coreSocketPath(null, fallbackParent: scratch.path);

      final folder = p.dirname(path);
      expect(p.dirname(folder), scratch.path);
      expect(_isPrivate(folder), isTrue);
    });

    test('makes a private folder when a relative path is named', () {
      final path = coreSocketPath('run/user', fallbackParent: scratch.path);

      expect(p.dirname(p.dirname(path)), scratch.path);
    });

    test('makes a private folder when the socket path would not fit', () {
      final deep = scratch.createTempSync('a' * 80);

      final path = coreSocketPath(deep.path, fallbackParent: scratch.path);

      expect(p.dirname(p.dirname(path)), scratch.path);
      expect(p.dirname(path), isNot(deep.path));
    });

    test('names a new socket each time', () {
      final account = scratch.createTempSync('account');

      expect(
        coreSocketPath(account.path, fallbackParent: scratch.path),
        isNot(coreSocketPath(account.path, fallbackParent: scratch.path)),
      );
    });
  });
}
