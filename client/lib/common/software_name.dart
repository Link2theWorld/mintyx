final _separator = RegExp(r'[/\\]');
final _exe = RegExp(r'\.exe(\.old(\.\d+)*)?$', caseSensitive: false);

const _coreNames = {'concord', 'concord.exe'};

String softwareNameOf(String process, String path) {
  if (_coreNames.contains(process.toLowerCase())) return 'Myntra';
  final steps = path.split(_separator);
  for (final step in steps) {
    if (step.length > 4 && step.toLowerCase().endsWith('.app')) {
      return step.substring(0, step.length - 4);
    }
  }
  // Claude Code is installed as a file named by its version alone.
  if (steps.length > 2 &&
      steps[steps.length - 2] == 'versions' &&
      steps[steps.length - 3].toLowerCase() == 'claude') {
    return 'Claude Code';
  }
  final name = process.isNotEmpty ? process : steps.last;
  return name.replaceFirst(_exe, '');
}
