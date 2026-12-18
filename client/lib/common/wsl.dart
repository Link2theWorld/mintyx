import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Modes the kill switch governs: VirtioProxy, Consomme in later WSL, or none.
const wslGuardedModes = {'virtioproxy', 'consomme', 'none'};

const wslCovered = 'covered';
const wslOutdated = 'outdated';

enum WslTool { wsl, tasklist }

typedef WslRunner =
    Future<ProcessResult> Function(WslTool tool, List<String> arguments);

class WslUnanswered implements Exception {
  const WslUnanswered();
}

class Wsl {
  final WslRunner? _run;

  const Wsl({WslRunner? run}) : _run = run;

  /// Null when no VM runs, as WSL is not started to ask; '' when none can say.
  /// A VM outlives its last distribution, so a registered one asks inside it.
  Future<String?> runningNetworkingMode() async {
    final running = await _distributions(['--list', '--running', '--quiet']);
    final mode = await _ask(running);
    if (mode != null) return mode;
    if (!await vmRunning()) return null;
    final registered = await _distributions(['--list', '--quiet']);
    return await _ask(registered.where((name) => !running.contains(name))) ??
        '';
  }

  Future<String?> _ask(Iterable<String> distributions) async {
    for (final distribution in distributions) {
      final answer = await _output(WslTool.wsl, [
        '--distribution',
        distribution,
        '--exec',
        'wslinfo',
        '--networking-mode',
      ]);
      final mode = answer?.trim().toLowerCase() ?? '';
      if (mode.isNotEmpty && mode != 'wsl1') return mode;
    }
    return null;
  }

  Future<List<String>> _distributions(List<String> arguments) async {
    final output = await _output(WslTool.wsl, arguments);
    if (output == null) throw const WslUnanswered();
    return const LineSplitter()
        .convert(output)
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  Future<bool> vmRunning() async {
    final output = await _output(WslTool.tasklist, [
      '/FI',
      'IMAGENAME eq vmmemWSL',
      '/FO',
      'CSV',
      '/NH',
    ]);
    if (output == null) throw const WslUnanswered();
    return output.toLowerCase().contains('"vmmemwsl"');
  }

  /// True once the VM is gone; a shutdown that outlasts the wait still goes on.
  Future<bool> shutdown() async {
    await _output(WslTool.wsl, [
      '--shutdown',
    ], timeout: const Duration(minutes: 2));
    try {
      return !await vmRunning();
    } on WslUnanswered {
      return false;
    }
  }

  Future<String?> _output(
    WslTool tool,
    List<String> arguments, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    try {
      final result = await (_run ?? _runTool)(tool, arguments).timeout(timeout);
      return result.exitCode == 0 ? result.stdout as String : null;
    } on Object {
      return null;
    }
  }
}

/// tasklist answers in the console code page; only its ASCII is read.
Future<ProcessResult> _runTool(WslTool tool, List<String> arguments) {
  final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
  const encoding = Utf8Codec(allowMalformed: true);
  return Process.run(
    '$systemRoot\\System32\\${tool.name}.exe',
    arguments,
    environment: const {'WSL_UTF8': '1'},
    stdoutEncoding: encoding,
    stderrEncoding: encoding,
  );
}
