import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/ai_callers.dart';
import 'package:fl_clash/common/ai_talks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory root;
  final now = DateTime(2026, 12, 24, 12);
  final alive = <int>{};

  setUp(() {
    root = Directory.systemTemp.createTempSync('ai_talks');
    alive.clear();
  });
  tearDown(() => root.deleteSync(recursive: true));

  String at(String path) => p.joinAll([root.path, ...path.split('/')]);

  void write(String path, String text, {Duration ago = Duration.zero}) {
    File(at(path))
      ..createSync(recursive: true)
      ..writeAsStringSync(text)
      ..setLastModifiedSync(now.subtract(ago));
  }

  Future<AiMachine> read() => AiMachineReader(
    home: root.path,
    support: at('support'),
    isAlive: (pid) async => alive.contains(pid),
    now: () => now,
  ).read();

  test('a computer without any of them reports nothing', () async {
    expect(await read(), const AiMachine());
  });

  group('Claude', () {
    void session(int pid, String id, String? status, {bool lives = true}) {
      if (lives) alive.add(pid);
      write(
        '.claude/sessions/$pid.json',
        jsonEncode({'pid': pid, 'sessionId': id, 'status': ?status}),
      );
    }

    test('believes the state a session keeps over its file date', () async {
      session(1, 'busy', 'busy');
      session(2, 'idle', 'idle');
      write(
        '.claude/projects/a/busy.jsonl',
        '',
        ago: const Duration(minutes: 9),
      );
      write('.claude/projects/a/idle.jsonl', '');
      expect((await read()).talks, {AiVendor.claude: (talks: 1, subtasks: 0)});
    });

    test('drops a busy session whose program died', () async {
      session(1, 'gone', 'busy', lives: false);
      write(
        '.claude/projects/a/gone.jsonl',
        '',
        ago: const Duration(minutes: 2),
      );
      expect((await read()).talks[AiVendor.claude]?.talks, 0);
    });

    test('drops a busy session nothing was written for in long', () async {
      session(1, 'stuck', 'busy');
      write(
        '.claude/projects/a/stuck.jsonl',
        '',
        ago: const Duration(hours: 1),
      );
      expect((await read()).talks[AiVendor.claude]?.talks, 0);
    });

    test('goes by the file date where no session says', () async {
      write('.claude/projects/a/now.jsonl', '');
      write(
        '.claude/projects/a/old.jsonl',
        '',
        ago: const Duration(minutes: 2),
      );
      expect((await read()).talks[AiVendor.claude]?.talks, 1);
    });

    test('counts subagents apart, workflows included', () async {
      session(1, 'main', 'busy');
      write('.claude/projects/a/main.jsonl', '');
      write('.claude/projects/a/main/subagents/agent-1.jsonl', '');
      write('.claude/projects/a/main/subagents/workflows/w/agent-2.jsonl', '');
      write('.claude/projects/a/main/subagents/workflows/w/journal.jsonl', '');
      write(
        '.claude/projects/a/main/subagents/agent-3.jsonl',
        '',
        ago: const Duration(minutes: 5),
      );
      expect((await read()).talks[AiVendor.claude], (talks: 1, subtasks: 2));
    });

    test('adds up the folders of split accounts', () async {
      write('.claude/projects/a/one.jsonl', '');
      write('.claude-work/projects/a/two.jsonl', '');
      write('.claudette/projects/a/three.jsonl', '');
      expect((await read()).talks[AiVendor.claude]?.talks, 2);
    });

    test('survives a session file caught halfway through a write', () async {
      write('.claude/projects/a/one.jsonl', '');
      write('.claude/sessions/1.json', '{"pid": 1, "sess');
      expect((await read()).talks[AiVendor.claude]?.talks, 1);
    });
  });

  group('Codex', () {
    const folder = '.codex/sessions/2026/12/24';

    String event(String type) =>
        '{"type":"event_msg","payload":{"type":"$type"}}';

    String rollout(List<String> events, {String source = 'user'}) => [
      '{"type":"session_meta","payload":{"thread_source":"$source"}}',
      ...events.map(event),
    ].join('\n');

    test('ignores fresh sessions before their first turn', () async {
      write('$folder/rollout-empty.jsonl', '');
      write('$folder/rollout-meta.jsonl', rollout([]));
      write(
        '$folder/rollout-settings.jsonl',
        rollout(['thread_settings_applied'], source: 'subagent'),
      );
      expect((await read()).talks[AiVendor.codex], (talks: 0, subtasks: 0));
    });

    test('counts a turn that started and has not ended', () async {
      write(
        '$folder/rollout-open.jsonl',
        rollout([
          'task_started',
          'task_complete',
          'task_started',
          'token_count',
        ]),
        ago: const Duration(minutes: 9),
      );
      write(
        '$folder/rollout-done.jsonl',
        rollout(['task_started', 'task_complete', 'thread_settings_applied']),
      );
      write(
        '$folder/rollout-stopped.jsonl',
        rollout(['task_started', 'turn_aborted']),
      );
      write(
        '$folder/rollout-crashed.jsonl',
        rollout(['task_started']),
        ago: const Duration(hours: 2),
      );
      expect((await read()).talks, {AiVendor.codex: (talks: 1, subtasks: 0)});
    });

    test('is not fooled by the marker inside what was said', () async {
      write(
        '.codex/sessions/2026/12/24/rollout-a.jsonl',
        '${rollout(['task_started'])}\n'
            '${jsonEncode({'text': '"type":"task_complete"'})}',
      );
      expect((await read()).talks[AiVendor.codex]?.talks, 1);
    });

    test('keeps a long turn open until its end reaches the tail', () async {
      const path = '$folder/rollout-a.jsonl';
      final text = jsonEncode({'text': 'x' * 600000});
      final open = [
        rollout([], source: 'subagent'),
        text,
        event('task_started'),
        text,
      ].join('\n');
      write(path, open);
      expect((await read()).talks[AiVendor.codex], (talks: 0, subtasks: 1));

      write(path, '$open\n${event('task_complete')}');
      expect((await read()).talks[AiVendor.codex], (talks: 0, subtasks: 0));
    });

    test('recognizes turn markers split across two reads', () async {
      const path = '$folder/rollout-split.jsonl';
      final padding = ' ' * (4096 - 6);
      for (final (events, talks) in [
        (['task_started'], 1),
        (['task_started', 'task_complete'], 0),
        (['task_started', 'turn_aborted'], 0),
      ]) {
        write(path, '${rollout(events)}$padding');
        expect((await read()).talks[AiVendor.codex]?.talks, talks);
      }
    });

    test('uses the latest turn even when only its end is in view', () async {
      const path = '$folder/rollout-resumed.jsonl';
      final first = rollout(['task_started']);
      final output = jsonEncode({'text': 'x' * 8000});
      final done = '$first\n$output\n${event('task_complete')}';
      write(path, done);
      expect((await read()).talks[AiVendor.codex]?.talks, 0);
      write(path, '$done\n${event('task_started')}');
      expect((await read()).talks[AiVendor.codex]?.talks, 1);
    });

    test('counts a conversation Orca links into its folders once', () async {
      const file = 'sessions/2026/12/24/rollout-a.jsonl';
      write('.codex/$file', rollout(['task_started']));
      write(
        'support/orca/codex-accounts/x/home/$file',
        rollout(['task_started']),
      );
      expect((await read()).talks[AiVendor.codex]?.talks, 1);
    });
  });

  group('Antigravity', () {
    void summaries(
      String folder,
      List<(String id, String status, String parent, Duration ago)> rows,
    ) {
      Directory(at(folder)).createSync(recursive: true);
      final database = sqlite3.open(at('$folder/conversation_summaries.db'))
        ..execute(
          'CREATE TABLE conversation_summaries (conversation_id text, '
          'status text, parent_conversation_id text, last_modified_time '
          'datetime)',
        );
      for (final (id, status, parent, ago) in rows) {
        database.execute(
          'INSERT INTO conversation_summaries VALUES (?,?,?,?)',
          [
            id,
            'CASCADE_RUN_STATUS_$status',
            parent,
            // The way its Go driver writes a time.
            now
                .toUtc()
                .subtract(ago)
                .toIso8601String()
                .replaceFirst('T', ' ')
                .replaceFirst('Z', '+00:00'),
          ],
        );
      }
      database.close();
      File(at('$folder/conversation_summaries.db')).setLastModifiedSync(now);
    }

    test('reads each conversation state and parent', () async {
      summaries('.gemini/antigravity', [
        ('a', 'RUNNING', '', Duration.zero),
        ('b', 'BUSY', 'a', Duration.zero),
        ('c', 'IDLE', '', Duration.zero),
        ('d', 'RUNNING', '', const Duration(hours: 3)),
      ]);
      expect((await read()).talks, {
        AiVendor.antigravity: (talks: 1, subtasks: 1),
      });
    });

    test('reads along with the log, and leaves none of its own', () async {
      summaries('.gemini/antigravity', [('a', 'RUNNING', '', Duration.zero)]);
      final path = at('.gemini/antigravity/conversation_summaries.db');
      final database = sqlite3.open(path)
        ..execute('PRAGMA journal_mode = WAL')
        ..execute(
          'INSERT INTO conversation_summaries '
          "SELECT 'b', status, '', last_modified_time "
          'FROM conversation_summaries',
        );
      File(path).setLastModifiedSync(now);
      expect(File('$path-wal').existsSync(), isTrue);
      expect((await read()).talks[AiVendor.antigravity]?.talks, 2);

      database.close();
      File(path).setLastModifiedSync(now);
      expect(File('$path-wal').existsSync(), isFalse);
      expect((await read()).talks[AiVendor.antigravity]?.talks, 2);
      expect(File('$path-wal').existsSync(), isFalse);
      expect(File('$path-shm').existsSync(), isFalse);
    });

    test('takes a conversation being written for one at work', () async {
      summaries('.gemini/antigravity', [
        ('a', 'IDLE', '', const Duration(minutes: 3)),
        ('b', 'IDLE', '', const Duration(minutes: 3)),
      ]);
      write('.gemini/antigravity/conversations/a.db-wal', '');
      expect((await read()).talks[AiVendor.antigravity]?.talks, 1);
    });

    test('believes a first turn that has no time yet', () async {
      summaries('.gemini/antigravity-cli', [
        ('a', 'RUNNING', '', now.toUtc().difference(DateTime.utc(1))),
        ('b', 'RUNNING', '', now.toUtc().difference(DateTime.utc(1))),
      ]);
      write(
        '.gemini/antigravity-cli/conversations/a.db',
        '',
        ago: const Duration(minutes: 10),
      );
      write(
        '.gemini/antigravity-cli/conversations/b.db',
        '',
        ago: const Duration(hours: 3),
      );
      expect((await read()).talks[AiVendor.antigravity]?.talks, 1);
    });

    test('lets go of a conversation the moment its turn is over', () async {
      summaries('.gemini/antigravity', [
        ('a', 'IDLE', '', const Duration(seconds: 40)),
      ]);
      write(
        '.gemini/antigravity/conversations/a.db',
        '',
        ago: const Duration(seconds: 10),
      );
      expect((await read()).talks[AiVendor.antigravity]?.talks, 0);
    });

    test('counts a conversation two programs list once', () async {
      for (final folder in ['antigravity', 'antigravity-cli']) {
        summaries('.gemini/$folder', [('a', 'RUNNING', '', Duration.zero)]);
      }
      expect((await read()).talks[AiVendor.antigravity]?.talks, 1);
    });

    test('finds the conversations T3 Code keeps to itself', () async {
      summaries('.t3/userdata/providers/antigravity/key/antigravity-acp', [
        ('a', 'RUNNING', '', Duration.zero),
      ]);
      expect((await read()).talks[AiVendor.antigravity]?.talks, 1);
    });
  });

  group('accounts', () {
    test('counts the ones a relay keeps, vendor by vendor', () async {
      for (final name in [
        'claude-a',
        'codex-a-pro',
        'codex-b-plus',
        'antigravity-a',
        'antigravity-b',
        'antigravity-c',
        'config',
      ]) {
        write('.cli-proxy-api/$name.json', 'not to be read');
      }
      expect((await read()).accounts, {
        AiVendor.codex: 2,
        AiVendor.antigravity: 3,
      });
    });

    test('forgets a tool left alone for weeks', () async {
      for (final name in ['a', 'b']) {
        write(
          '.antigravity_tools/accounts/$name.json',
          '',
          ago: const Duration(days: 20),
        );
      }
      expect((await read()).accounts, isEmpty);
    });
  });
}
