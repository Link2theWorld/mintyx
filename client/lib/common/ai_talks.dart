import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' show max, min;

import 'package:fl_clash/common/ai_callers.dart';
import 'package:fl_clash/core/desktop/process_probe.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

typedef AiTalks = ({int talks, int subtasks});

@immutable
class AiMachine {
  const AiMachine({this.talks = const {}, this.accounts = const {}});

  /// Holds every vendor whose program has run here, idle or not.
  final Map<AiVendor, AiTalks> talks;

  final Map<AiVendor, int> accounts;

  @override
  bool operator ==(Object other) =>
      other is AiMachine &&
      mapEquals(other.talks, talks) &&
      mapEquals(other.accounts, accounts);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(talks.values),
    Object.hashAllUnordered(accounts.values),
  );
}

/// A record nobody touched for this long belongs to a program that died before
/// it could write that it was done.
const _abandoned = Duration(minutes: 30);

/// Where a program says nothing of its state, a file this fresh is at work.
const _fresh = Duration(seconds: 60);

/// Antigravity still tidies a conversation's file this long after its last turn.
const _tidying = Duration(seconds: 90);

const _accountsKept = Duration(days: 7);

/// Longer than any line Codex writes after a turn ends.
const _codexTail = 256 * 1024;
const _codexBlock = 4 * 1024;

class AiMachineReader {
  AiMachineReader({
    required this.home,
    required this.support,
    Future<bool> Function(int pid)? isAlive,
    DateTime Function()? now,
  }) : _isAlive = isAlive ?? _isPidAlive,
       _now = now ?? DateTime.now;

  static AiMachineReader? ofHost() {
    final environment = Platform.environment;
    final home = environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
    if (home == null || home.isEmpty) return null;
    return AiMachineReader(
      home: home,
      support: Platform.isMacOS
          ? p.join(home, 'Library', 'Application Support')
          : Platform.isWindows
          ? environment['APPDATA'] ?? p.join(home, 'AppData', 'Roaming')
          : environment['XDG_CONFIG_HOME'] ?? p.join(home, '.config'),
    );
  }

  final String home;

  final String support;
  final Future<bool> Function(int pid) _isAlive;
  final DateTime Function() _now;

  Future<AiMachine> read() async => AiMachine(
    talks: {
      AiVendor.claude: ?await _claude(),
      AiVendor.codex: ?_codex(),
      AiVendor.antigravity: ?_antigravity(),
    },
    accounts: _accounts(),
  );

  bool _within(DateTime? time, Duration span) =>
      time != null && _now().difference(time) < span;

  /// The vendor's own folder, and the ones people split accounts into.
  Iterable<String> _homes(String name, String holding) sync* {
    final seen = <String>{};
    for (final folder in _children(home).whereType<Directory>()) {
      final base = p.basename(folder.path);
      if (base != name && !base.startsWith('$name-')) continue;
      final inside = Directory(p.join(folder.path, holding));
      if (inside.existsSync() && seen.add(_real(inside))) yield folder.path;
    }
  }

  Future<AiTalks?> _claude() async {
    var found = false;
    var talks = 0;
    var subtasks = 0;
    for (final folder in _homes('.claude', 'projects')) {
      found = true;
      final busy = <String>{};
      final told = <String>{};
      for (final file in _children(p.join(folder, 'sessions'))) {
        if (p.extension(file.path) != '.json') continue;
        final session = _json(file.path);
        final id = session?['sessionId'];
        final status = session?['status'];
        final pid = session?['pid'];
        if (id is! String || status is! String || pid is! int) continue;
        if (!await _isAlive(pid)) continue;
        told.add(id);
        if (status == 'busy') busy.add(id);
      }
      for (final project in _children(
        p.join(folder, 'projects'),
      ).whereType<Directory>()) {
        for (final file in _children(project.path).whereType<File>()) {
          if (p.extension(file.path) != '.jsonl') continue;
          final id = p.basenameWithoutExtension(file.path);
          final isBusy = busy.contains(id);
          if (told.contains(id) && !isBusy) continue;
          final touched = _touched(file.path);
          if (id.startsWith('agent-')) {
            if (_within(touched, _fresh)) subtasks++;
            continue;
          }
          final helpers = isBusy || _within(touched, _fresh)
              ? _helpers(p.join(project.path, id, 'subagents'))
              : 0;
          if (_within(touched, isBusy ? _abandoned : _fresh) || helpers > 0) {
            talks++;
            subtasks += helpers;
          }
        }
      }
    }
    return found ? (talks: talks, subtasks: subtasks) : null;
  }

  int _helpers(String folder) => _tree(folder, 3)
      .where(
        (file) =>
            p.basename(file).startsWith('agent-') &&
            p.extension(file) == '.jsonl' &&
            _within(_touched(file), _fresh),
      )
      .length;

  AiTalks? _codex() {
    final folders = [
      for (final folder in _homes('.codex', 'sessions'))
        p.join(folder, 'sessions'),
      for (final account in _children(
        p.join(support, 'orca', 'codex-accounts'),
      ))
        p.join(account.path, 'home', 'sessions'),
    ];
    var found = false;
    var talks = 0;
    var subtasks = 0;
    // Tools that split accounts link the same conversations into each.
    final seen = <String>{};
    for (final folder in folders) {
      if (!Directory(folder).existsSync()) continue;
      found = true;
      for (final file in _tree(folder, 4)) {
        if (p.extension(file) != '.jsonl' ||
            !_within(_touched(file), _abandoned) ||
            !seen.add(p.basename(file))) {
          continue;
        }
        final isSubtask = _isCodexTurnOpen(file);
        if (isSubtask == null) continue;
        isSubtask ? subtasks++ : talks++;
      }
    }
    return found ? (talks: talks, subtasks: subtasks) : null;
  }

  /// Null when no turn is open, else whether another conversation started it.
  bool? _isCodexTurnOpen(String path) {
    RandomAccessFile? file;
    try {
      file = File(path).openSync();
      final length = file.lengthSync();
      final start = max(0, length - _codexBlock);
      var tail = _readRange(file, start, length);
      var open = _lastTurnOpen(tail);
      if (open == null && start > 0) {
        final from = max(0, length - _codexTail);
        // Rejoin split markers before assuming a turn started outside the tail.
        tail = _readRange(file, from, start) + tail;
        open = _lastTurnOpen(tail);
      }
      if (open == false || (open == null && length <= _codexTail)) return null;
      final head = tail.length == length
          ? tail.substring(0, min(length, _codexBlock))
          : _readRange(file, 0, _codexBlock);
      final source = _threadSource.firstMatch(head)?.group(1);
      return source != null
          ? source != 'user'
          : head.contains('"source":{"subagent"');
    } on FileSystemException {
      return null;
    } finally {
      file?.closeSync();
    }
  }

  static String _readRange(RandomAccessFile file, int start, int end) {
    file.setPositionSync(start);
    return latin1.decode(file.readSync(end - start));
  }

  static final _turnEvent = RegExp(
    '"type":"(task_started|task_complete|turn_aborted)"',
  );

  static bool? _lastTurnOpen(String text) {
    final marker = _turnEvent.allMatches(text).lastOrNull;
    return marker == null ? null : marker[1] == 'task_started';
  }

  static final _threadSource = RegExp('"thread_source":"([a-z_]+)"');

  AiTalks? _antigravity() {
    final folders = [
      for (final folder in _children(p.join(home, '.gemini')))
        if (p.basename(folder.path).startsWith('antigravity')) folder.path,
      // These two sign Antigravity in apart from the program's own folder.
      for (final profile in _children(
        p.join(home, '.t3', 'userdata', 'providers', 'antigravity'),
      ))
        for (final folder in _children(profile.path)) folder.path,
      for (final folder in _children(
        p.join(support, 'orca', 'antigravity-agy-chat'),
      )) ...[
        folder.path,
        for (final inner in _children(folder.path)) inner.path,
      ],
    ];
    var found = false;
    var talks = 0;
    var subtasks = 0;
    // The program also lists the conversations of its command line.
    final seen = <String>{};
    for (final folder in folders) {
      final summaries = p.join(folder, 'conversation_summaries.db');
      if (!File(summaries).existsSync()) continue;
      found = true;
      final written = <String, DateTime>{};
      for (final file in _children(p.join(folder, 'conversations'))) {
        final time = _touched(file.path);
        if (time == null || !_within(time, _abandoned)) continue;
        final id = p.basename(file.path).split('.').first;
        if (written[id]?.isAfter(time) ?? false) continue;
        written[id] = time;
      }
      if (written.isEmpty &&
          !_within(_touched(summaries), _abandoned) &&
          !_within(_touched('$summaries-wal'), _abandoned)) {
        continue;
      }
      for (final row in _summaries(summaries, written.keys)) {
        final id = '${row['conversation_id']}';
        final wrote = written[id];
        final said = DateTime.tryParse('${row['last_modified_time']}');
        final isRunning = _antigravityRunning.contains(row['status'])
            // The time stays blank until the first turn is over.
            ? wrote != null || _within(said, _abandoned)
            : wrote != null &&
                  _within(wrote, _fresh) &&
                  (said == null || wrote.difference(said) > _tidying);
        if (!isRunning || !seen.add(id)) continue;
        '${row['parent_conversation_id']}'.isEmpty ? talks++ : subtasks++;
      }
    }
    return found ? (talks: talks, subtasks: subtasks) : null;
  }

  static const _antigravityRunning = {
    'CASCADE_RUN_STATUS_RUNNING',
    'CASCADE_RUN_STATUS_BUSY',
    'CASCADE_RUN_STATUS_CANCELING',
  };

  List<Row> _summaries(String path, Iterable<String> written) {
    final uri = Uri.file(path);
    // The program keeps a log beside it while it runs. Once that is gone, a
    // plain read-only open would leave a log of its own in the folder.
    for (final query in [
      if (File('$path-wal').existsSync()) {'mode': 'ro'},
      {'mode': 'ro', 'immutable': '1'},
    ]) {
      Database? database;
      try {
        database = sqlite3.open(
          '${uri.replace(queryParameters: query)}',
          mode: OpenMode.readOnly,
          uri: true,
        );
        return database.select(
          'SELECT conversation_id, status, parent_conversation_id, '
          'last_modified_time FROM conversation_summaries '
          "WHERE status <> 'CASCADE_RUN_STATUS_IDLE' OR conversation_id IN "
          '(${List.filled(written.length, '?').join(',')})',
          [...written],
        );
      } on SqliteException {
        continue;
      } finally {
        database?.close();
      }
    }
    return const [];
  }

  /// Counted by file and folder names: the files hold the sign-ins.
  Map<AiVendor, int> _accounts() {
    final counts = <AiVendor, int>{};
    void add(AiVendor vendor, Iterable<FileSystemEntity> accounts) {
      final kept = accounts
          .where((account) => _within(_touched(account.path), _accountsKept))
          .length;
      if (kept > (counts[vendor] ?? 1)) counts[vendor] = kept;
    }

    final relayed = _children(p.join(home, '.cli-proxy-api'))
        .whereType<File>()
        .where((file) => p.extension(file.path) == '.json')
        .toList();
    for (final vendor in AiVendor.values) {
      add(
        vendor,
        relayed.where(
          (file) => p.basename(file.path).startsWith('${vendor.name}-'),
        ),
      );
    }
    add(
      AiVendor.antigravity,
      _children(
        p.join(home, '.antigravity_tools', 'accounts'),
      ).where((file) => p.extension(file.path) == '.json'),
    );
    add(
      AiVendor.antigravity,
      _children(
        p.join(home, '.t3', 'userdata', 'providers', 'antigravity'),
      ).whereType<Directory>(),
    );
    add(
      AiVendor.codex,
      _children(
        p.join(support, 'orca', 'codex-accounts'),
      ).whereType<Directory>(),
    );
    return counts;
  }
}

List<FileSystemEntity> _children(String folder) {
  try {
    return Directory(folder).listSync();
  } on FileSystemException {
    return const [];
  }
}

Iterable<String> _tree(String folder, int depth) sync* {
  for (final entity in _children(folder)) {
    if (entity is File) {
      yield entity.path;
    } else if (entity is Directory && depth > 0) {
      yield* _tree(entity.path, depth - 1);
    }
  }
}

DateTime? _touched(String path) {
  final stat = FileStat.statSync(path);
  return stat.type == FileSystemEntityType.notFound ? null : stat.modified;
}

String _real(Directory folder) {
  try {
    return folder.resolveSymbolicLinksSync();
  } on FileSystemException {
    return folder.path;
  }
}

Map<String, Object?>? _json(String path) {
  try {
    return switch (jsonDecode(File(path).readAsStringSync())) {
      final Map<String, Object?> map => map,
      _ => null,
    };
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  }
}

/// Without a process of its own for each question, unlike [isProcessAlive].
Future<bool> _isPidAlive(int pid) async {
  if (Platform.isWindows) return isProcessAlive(pid);
  // One this user may not signal is a stranger that took the number over.
  return pid > 0 && _kill(pid, 0) == 0;
}

final _kill = DynamicLibrary.process()
    .lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>(
      'kill',
    );
