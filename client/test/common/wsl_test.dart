import 'dart:io';

import 'package:fl_clash/common/wsl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<List<String>> calls;

  const running = '--list --running --quiet';
  const registered = '--list --quiet';
  ProcessResult answer(String out) => ProcessResult(0, 0, out, '');
  final noVm = answer('INFO: No tasks are running.\r\n');
  final vm = answer('"vmmemWSL","4321","Services","0","1,024 K"\r\n');

  /// Replies go by the distribution asked, the joined wsl.exe arguments, or
  /// 'tasklist'; anything else fails.
  Wsl wsl(Map<String, ProcessResult> replies) {
    calls = [];
    return Wsl(
      run: (tool, arguments) async {
        calls.add([tool.name, ...arguments]);
        final asked = switch (tool) {
          WslTool.tasklist => 'tasklist',
          WslTool.wsl when arguments.first == '--distribution' => arguments[1],
          WslTool.wsl => arguments.join(' '),
        };
        return replies[asked] ?? ProcessResult(0, 1, '', 'no reply');
      },
    );
  }

  test('a stopped WSL is not started to ask its mode', () async {
    final mode = await wsl({
      running: answer(''),
      'tasklist': noVm,
    }).runningNetworkingMode();

    expect(mode, isNull);
    expect(calls.map((call) => call.first), ['wsl', 'tasklist']);
  });

  test('the first running distribution that answers gives the mode', () async {
    final mode = await wsl({
      running: answer('docker-desktop\r\nUbuntu-22.04\r\n'),
      'Ubuntu-22.04': answer('NAT\n'),
    }).runningNetworkingMode();

    expect(mode, 'nat');
    expect(calls.last, [
      'wsl',
      '--distribution',
      'Ubuntu-22.04',
      '--exec',
      'wslinfo',
      '--networking-mode',
    ]);
  });

  test('a WSL 1 distribution has no VM to speak for', () async {
    final mode = await wsl({
      running: answer('Legacy\nUbuntu\n'),
      'Legacy': answer('wsl1\n'),
      'Ubuntu': answer('virtioproxy\n'),
    }).runningNetworkingMode();
    final alone = await wsl({
      running: answer('Legacy\n'),
      'Legacy': answer('wsl1\n'),
      'tasklist': noVm,
    }).runningNetworkingMode();

    expect(mode, 'virtioproxy');
    expect(alone, isNull);
  });

  test('a VM left without a distribution is asked through another', () async {
    final mode = await wsl({
      running: answer(''),
      'tasklist': vm,
      registered: answer('Ubuntu\n'),
      'Ubuntu': answer('nat\n'),
    }).runningNetworkingMode();

    expect(mode, 'nat');
  });

  test('a running WSL that will not say reads as unknown', () async {
    final mode = await wsl({
      running: answer('Ubuntu\n'),
      'tasklist': vm,
      registered: answer('Ubuntu\n'),
    }).runningNetworkingMode();

    expect(mode, '');
    expect(wslGuardedModes.contains(mode), isFalse);
  });

  test('a WSL or tasklist that does not answer tells nothing', () async {
    final missing = Wsl(
      run: (_, _) async => throw const ProcessException('wsl.exe', []),
    );

    await expectLater(
      missing.runningNetworkingMode(),
      throwsA(isA<WslUnanswered>()),
    );
    await expectLater(
      wsl({running: answer('')}).runningNetworkingMode(),
      throwsA(isA<WslUnanswered>()),
    );
  });

  test('a shutdown counts only once the VM is gone', () async {
    expect(await wsl({'tasklist': noVm}).shutdown(), isTrue);
    expect(calls.first, ['wsl', '--shutdown']);
    expect(await wsl({'tasklist': vm}).shutdown(), isFalse);
    expect(await wsl({}).shutdown(), isFalse);
  });
}
