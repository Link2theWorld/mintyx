import 'package:fl_clash/common/software_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a process goes by the software it belongs to', () {
    const chrome = '/Applications/Google Chrome.app/Contents';
    for (final (process, path, name) in [
      ('Google Chrome', '$chrome/MacOS/Google Chrome', 'Google Chrome'),
      (
        'Google Chrome Helper',
        '$chrome/Frameworks/Google Chrome Framework.framework/Helpers/'
            'Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper',
        'Google Chrome',
      ),
      ('chrome.exe', r'C:\Program Files\Google\Chrome\chrome.exe', 'chrome'),
      ('claude.exe.old.17', '', 'claude'),
      ('2.1.0', '/opt/share/claude/versions/2.1.0', 'Claude Code'),
      ('concord', '/Applications/Myntra.app/Contents/concord', 'Myntra'),
      ('curl', '/usr/bin/curl', 'curl'),
      ('', '/usr/bin/curl', 'curl'),
      ('', '', ''),
    ]) {
      expect(softwareNameOf(process, path), name, reason: '$process $path');
    }
  });
}
