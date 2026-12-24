import 'package:flutter/foundation.dart';

enum AiVendor { claude, codex, antigravity }

enum AiCallKind {
  /// Takes the sign-in and answers other programs with it.
  relay,

  quota,

  coding,

  /// An interpreter or a command line client: someone's own script.
  script,
  other,
}

@immutable
class AiSoftware {
  const AiSoftware(this.name, this.kind, {this.quotaOf = const {}});

  final String name;
  final AiCallKind kind;

  /// Vendors whose chats a [AiCallKind.coding] app leaves to their own
  /// programs, so that what it asks them itself is the quota.
  final Set<AiVendor> quotaOf;

  AiCallKind kindFor(Set<AiVendor> vendors) =>
      quotaOf.any(vendors.contains) ? AiCallKind.quota : kind;
}

/// Model and quota requests share their hosts at every vendor, so a host only
/// says whose it is.
AiVendor? aiVendorOf(String host) => switch (host.toLowerCase()) {
  'api.anthropic.com' ||
  'claude.ai' ||
  'platform.claude.com' ||
  'console.anthropic.com' => AiVendor.claude,
  'chatgpt.com' || 'api.openai.com' || 'auth.openai.com' => AiVendor.codex,
  'generativelanguage.googleapis.com' ||
  'aicode.googleapis.com' ||
  'businessaicode.googleapis.com' => AiVendor.antigravity,
  final host when _cloudCode.hasMatch(host) => AiVendor.antigravity,
  _ => null,
};

final _cloudCode = RegExp(
  r'^([a-z]+-)?cloudcode-pa(\.sandbox)?\.googleapis\.com$',
);

/// Null for what is no background request: a vendor's own program, a browser or
/// this app.
AiSoftware? aiSoftwareOf(String process, String path) {
  final full = path.isEmpty ? process : path;
  final steps = full.split(_separator);
  final file = steps.last;
  if (file.isEmpty) return null;
  final program = _withoutExe(file);
  final key = program.toLowerCase();
  final bundle = steps
      .where((step) => step.toLowerCase().endsWith('.app'))
      .map((step) => step.substring(0, step.length - 4))
      .firstOrNull;
  final app = bundle?.toLowerCase();
  if (_isVendorProgram(key, steps) || _vendorApps.contains(app ?? key)) {
    return null;
  }
  if (_browsers.any((name) => app == name || key.startsWith(name)) ||
      (app ?? key).startsWith('myntra')) {
    return null;
  }
  final known = _catalog[app] ?? _catalog[key];
  if (known != null) return known;
  if (_relayCores.any(key.startsWith)) {
    return const AiSoftware('CLIProxyAPI', AiCallKind.relay);
  }
  if ((app ?? key).startsWith('t3 code')) return _t3Code;
  if (bundle != null) return AiSoftware(bundle, AiCallKind.other);
  final script = _interpreters.entries
      .where((entry) => entry.key.hasMatch(key))
      .firstOrNull;
  return script != null
      ? AiSoftware(script.value, AiCallKind.script)
      : AiSoftware(program, AiCallKind.other);
}

final _separator = RegExp(r'[/\\]');

/// Claude Code updates itself on Windows by renaming the file that is running,
/// to `claude.exe.old.<time>.<pid>`, and conversations already open go on from it.
final _exe = RegExp(r'\.exe(\.old(\.\d+)*)?$', caseSensitive: false);

String _withoutExe(String file) => file.replaceFirst(_exe, '');

bool _isVendorProgram(String key, List<String> steps) {
  if (const {
        'claude',
        'codex',
        'codex-code-mode-host',
        'codex-voice-host',
        'chatgpt',
        'agy',
        'antigravity',
      }.contains(key) ||
      key.startsWith('codex-x86_64-') ||
      key.startsWith('codex-aarch64-') ||
      key.startsWith('language_server')) {
    return true;
  }
  // The installer names Claude Code's file by its version alone.
  final parent = steps.length - 2;
  return parent > 0 &&
      steps[parent] == 'versions' &&
      steps[parent - 1].toLowerCase() == 'claude';
}

const _vendorApps = {
  'claude',
  'codex',
  'chatgpt',
  'chatgpt classic',
  'chatgpt atlas',
  'antigravity',
  'antigravity ide',
};

const _browsers = {
  'com.apple.webkit',
  'safari',
  'google chrome',
  'chrome',
  'chromium',
  'firefox',
  'microsoft edge',
  'msedge',
  'brave browser',
  'brave',
  'arc',
  'dia',
  'opera',
  'vivaldi',
  'zen',
};

/// The core several relays carry inside, under its own name.
const _relayCores = {'cli-proxy-api', 'cliproxyapi'};

final _interpreters = {
  RegExp(r'^node$'): 'Node.js',
  RegExp(r'^bun$'): 'Bun',
  RegExp(r'^deno$'): 'Deno',
  RegExp(r'^pythonw?[\d.]*$'): 'Python',
  RegExp(r'^curl$'): 'curl',
  RegExp(r'^(pwsh|powershell)$'): 'PowerShell',
};

const _t3Code = AiSoftware('T3 Code', AiCallKind.coding);

const _allVendors = {AiVendor.claude, AiVendor.codex, AiVendor.antigravity};

/// By the lower case name of the app's bundle or of its program.
final _catalog = <String, AiSoftware>{
  for (final (kind, name, others) in _software)
    for (final key in [name.toLowerCase(), ...others])
      key: AiSoftware(name, kind),
  for (final (name, others, quotaOf) in _quotaReadingWorkbenches)
    for (final key in [name.toLowerCase(), ...others])
      key: AiSoftware(name, AiCallKind.coding, quotaOf: quotaOf),
};

const _quotaReadingWorkbenches = [
  ('Orca', <String>[], _allVendors),
  ('Paradev', ['superset'], _allVendors),
  ('Paseo', <String>[], {AiVendor.claude, AiVendor.codex}),
  ('Nimbalyst', ['crystal'], {AiVendor.claude}),
  ('Synara', <String>[], {AiVendor.claude}),
];

const _software = [
  (AiCallKind.coding, 'OpenClaw', <String>[]),
  (AiCallKind.coding, 'Hermes', ['hermes-agent', 'hermes-acp']),
  (AiCallKind.coding, 'OpenCode', ['opencode-desktop']),
  (AiCallKind.coding, 'Zed', <String>[]),
  (AiCallKind.coding, 'Cline', ['cline-app', 'cline-cli']),
  (AiCallKind.coding, 'Warp', <String>[]),
  (AiCallKind.coding, 'Goose', ['goosed']),
  (AiCallKind.coding, 'Cherry Studio', <String>[]),
  (AiCallKind.coding, 'AionUi', <String>[]),
  (AiCallKind.coding, 'Vibe Kanban', ['vibe-kanban-tauri', 'vibe-kanban']),
  (AiCallKind.coding, 'Kilo Code', ['kilo', 'kilocode']),
  (AiCallKind.coding, 'opcode', ['opcode-web']),
  (AiCallKind.coding, 'Agent Orchestrator', ['agent-orchestrator']),
  (AiCallKind.coding, 'Aperant', ['auto-claude']),
  (AiCallKind.coding, 'Claude Squad', ['claude-squad']),
  (AiCallKind.coding, 'CodePilot', <String>[]),
  (AiCallKind.coding, 'Emdash', <String>[]),
  (AiCallKind.coding, 'Jean', <String>[]),
  (AiCallKind.coding, 'Sculptor', <String>[]),
  (AiCallKind.coding, 'cmux', <String>[]),
  (AiCallKind.coding, 'Conductor', <String>[]),
  (AiCallKind.coding, 'Cursor', ['cursor-agent']),
  (AiCallKind.coding, 'Devin', ['windsurf']),
  (AiCallKind.coding, 'Kiro', ['kiro-cli', 'kiro-cli-chat']),
  (AiCallKind.coding, 'Trae', ['trae cn']),
  (AiCallKind.coding, 'Factory', ['droid']),
  (AiCallKind.coding, 'Amp', <String>[]),
  (AiCallKind.coding, 'VS Code', ['visual studio code', 'code']),
  (AiCallKind.coding, 'Xcode', <String>[]),
  (
    AiCallKind.quota,
    'CodexBar',
    [
      'codexbarcli',
      'codexbarclaudewatchdog',
      'codexbarclaudewebprobe',
      'codexbarwidget',
    ],
  ),
  (AiCallKind.quota, 'CC Switch', ['cc-switch']),
  (AiCallKind.quota, 'Cockpit Tools', ['cockpit-tools']),
  (AiCallKind.quota, 'ccusage', <String>[]),
  (AiCallKind.quota, 'CodeBurn', ['codeburnmenubar', 'codeburn-menubar']),
  (AiCallKind.quota, 'tokscale', <String>[]),
  (AiCallKind.quota, 'Token Monitor', <String>[]),
  (AiCallKind.quota, 'TokenMonitor', ['token-monitor']),
  (AiCallKind.quota, 'OpenUsage', ['openusage-cli']),
  (AiCallKind.quota, 'Claude Usage', <String>[]),
  (AiCallKind.quota, 'Codenotch', <String>[]),
  (AiCallKind.quota, 'TokenTracker', <String>[]),
  (AiCallKind.quota, 'ClaudeBar', <String>[]),
  (AiCallKind.quota, 'CCSeva', <String>[]),
  (AiCallKind.quota, 'Syrtis', <String>[]),
  (AiCallKind.quota, 'TokenEater', <String>[]),
  (AiCallKind.quota, 'ClaudeUsageBar', <String>[]),
  (AiCallKind.quota, 'Usage4Claude', <String>[]),
  (AiCallKind.quota, 'CodexIsland', <String>[]),
  (AiCallKind.quota, 'Usage Monitor for Claude', ['usagemonitorforclaude']),
  (AiCallKind.quota, 'Quosparr', <String>[]),
  (AiCallKind.quota, 'ClaudeUsage', <String>[]),
  (AiCallKind.quota, 'CCBar', <String>[]),
  (AiCallKind.quota, 'SessionWatcher', <String>[]),
  (AiCallKind.quota, 'AI Token Monitor', ['ai-token-monitor']),
  (AiCallKind.relay, 'OmniRoute', <String>[]),
  (AiCallKind.relay, 'New API', ['new-api-app', 'new-api', 'one-api']),
  (AiCallKind.relay, 'sub2api', <String>[]),
  (AiCallKind.relay, 'Claude Code Router', ['claude-code-router']),
  (
    AiCallKind.relay,
    'Antigravity Tools',
    ['antigravity-tools', 'antigravity-server'],
  ),
  (AiCallKind.relay, 'Antigravity Manager', ['antigravity-manager']),
  (AiCallKind.relay, 'Quotio', <String>[]),
  (AiCallKind.relay, 'EasyCLIProxyAPI', ['cpa-gui']),
  (AiCallKind.relay, 'VibeProxy', ['cliproxymenubar']),
  (AiCallKind.relay, 'Meridian', ['meridian desktop']),
  (AiCallKind.relay, 'ProxyPal', <String>[]),
];
