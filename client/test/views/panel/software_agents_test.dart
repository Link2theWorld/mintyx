import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/software/software.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/context_menu.dart';
import '../../helpers/fake_panel.dart';
import 'ops_harness.dart';

const _look = Duration(seconds: 5);

void main() {
  late FakePanels panels;
  late List<String> commands;

  setUp(() {
    panels = FakePanels()
      ..apps = const PanelApps(
        supported: true,
        apps: [
          PanelApp(id: 'claude-code', category: 'ai', installed: true),
          PanelApp(id: 'codex', category: 'ai', installed: true),
        ],
      );
    commands = [];
  });

  Future<void> open(
    WidgetTester tester,
    String appId, {
    Size size = const Size(760, 900),
    List<String> folders = const [],
  }) => pumpOpsPage(
    tester,
    panels,
    PanelAppView(serverId: 'tokyo', appId: appId, onOpenTerminal: commands.add),
    size: size,
    preferenceValues: {
      if (folders.isNotEmpty) 'panel_agent_folders.tokyo': folders,
    },
  );

  void changeAgent(
    String id,
    PanelCodingAgent Function(PanelCodingAgent agent) change,
  ) => panels.codingAgents = panels.codingAgents.copyWith(
    agents: [
      for (final agent in panels.codingAgents.agents)
        agent.id == id ? change(agent) : agent,
    ],
  );

  int looks() => panels.calls.where((call) => call == 'codingAgents').length;

  bool isSelected(WidgetTester tester, String label) =>
      tester.widget<Chip>(find.widgetWithText(Chip, label)).selected;

  Future<List<String>> saved() => preferences.getPanelAgentFolders('tokyo');

  testWidgets('starts the agent in its home folder', (tester) async {
    await open(tester, 'claude-code');
    final l = currentAppLocalizations;

    expect(find.text('xiaoming@example.com'), findsOneWidget);
    expect(find.text(l.panelAgentPlan('Max')), findsOneWidget);
    expect(find.text(l.panelAgentSignInTitle), findsNothing);

    await tester.tap(find.text(l.panelAgentStart));
    await tester.pumpAndSettle();

    expect(commands, ['claude']);
    expect(await saved(), ['']);
  });

  testWidgets('starts in the folder last used, quoted for the shell', (
    tester,
  ) async {
    const folder = "/srv/it's here; rm -rf ~";
    panels.folders[folder] = const [];
    await open(tester, 'claude-code', folders: [folder, '', '/srv/blog']);
    final l = currentAppLocalizations;

    expect(isSelected(tester, "it's here; rm -rf ~"), isTrue);
    expect(find.text(folder), findsOneWidget);

    await tester.tap(find.text(l.panelAgentStart));
    await tester.pumpAndSettle();

    expect(commands, [r"cd '/srv/it'\''s here; rm -rf ~' && claude"]);
    expect(await saved(), [folder, '', '/srv/blog']);
  });

  testWidgets('a folder that is gone leaves the list', (tester) async {
    await open(tester, 'codex', folders: ['/srv/gone', '/srv/blog']);
    final l = currentAppLocalizations;

    await tester.ensureVisible(find.text(l.panelAgentStart));
    await tester.tap(find.text(l.panelAgentStart));
    await tester.pumpAndSettle();

    expect(commands, isEmpty);
    expect(find.text(l.panelAgentFolderGone), findsOneWidget);
    expect(find.text('gone'), findsNothing);
    expect(isSelected(tester, l.panelFilesHome), isTrue);
    expect(await saved(), ['/srv/blog']);
  });

  testWidgets('a recent folder can be taken off the list', (tester) async {
    await open(tester, 'claude-code', folders: ['/srv/blog', '/srv/shop']);
    final l = currentAppLocalizations;

    await rightClick(tester, find.text('shop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.remove));
    await tester.pumpAndSettle();

    expect(find.text('shop'), findsNothing);
    expect(await saved(), ['/srv/blog']);
  });

  testWidgets('picks a folder on the server, or makes one', (tester) async {
    panels.folders['/root'] = const [
      PanelFileEntry(name: '.ssh', kind: 'dir'),
      PanelFileEntry(name: 'notes.txt', kind: 'file'),
      PanelFileEntry(name: 'site', kind: 'link', targetKind: 'dir'),
    ];
    panels.folders['/root/site'] = const [];
    await open(tester, 'claude-code');
    final l = currentAppLocalizations;

    await tester.tap(find.text(l.panelAgentPickFolder));
    await tester.pumpAndSettle();
    expect(find.text('.ssh'), findsNothing);
    expect(find.text('notes.txt'), findsNothing);

    await tester.tap(find.text('site'));
    await tester.pumpAndSettle();
    expect(find.text('/root/site'), findsOneWidget);
    expect(find.text(l.panelSiteFolderNone), findsOneWidget);

    await tester.tap(find.byTooltip(l.panelAuditActionFileFolder));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'a/b');
    await tester.pumpAndSettle();
    await tapDialogButton(tester, l.submit);
    expect(find.text(l.panelAgentFolderNameInvalid), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'blog');
    await tester.pumpAndSettle();
    await tapDialogButton(tester, l.submit);
    expect(find.text('/root/site/blog'), findsOneWidget);

    await tester.tap(find.text(l.panelSiteFolderUse));
    await tester.pumpAndSettle();
    expect(isSelected(tester, 'blog'), isTrue);

    await tester.tap(find.text(l.panelAgentStart));
    await tester.pumpAndSettle();
    expect(commands, ["cd '/root/site/blog' && claude"]);
    expect(await saved(), ['/root/site/blog']);
  });

  testWidgets('signing in to Codex shows the way and updates by itself', (
    tester,
  ) async {
    await open(tester, 'codex');
    final l = currentAppLocalizations;

    expect(find.text(l.panelAgentDeviceCodeSwitch), findsOneWidget);
    expect(find.text(l.panelAgentStepEnter), findsOneWidget);
    expect(find.text(l.panelAgentStepPaste), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, l.panelAccountSignIn));
    await tester.pump();
    expect(commands, ['codex login --device-auth']);
    expect(find.text(l.panelAgentWaiting), findsOneWidget);

    await tester.pump(_look);
    expect(find.text(l.panelAgentWaiting), findsOneWidget);

    changeAgent(
      'codex',
      (agent) => agent.copyWith(signedIn: true, plan: 'chatgpt'),
    );
    await tester.pump(_look);
    await tester.pumpAndSettle();
    expect(find.text(l.panelAgentSignInTitle), findsNothing);
    expect(find.text(l.panelAgentSignedInDone('Codex')), findsOneWidget);
    expect(find.text(l.panelAgentPlanChatgpt), findsOneWidget);

    final settled = looks();
    await tester.pump(_look * 3);
    expect(looks(), settled);
  });

  testWidgets('Claude Code takes its code the other way', (tester) async {
    changeAgent('claude-code', (agent) => agent.copyWith(signedIn: false));
    await open(tester, 'claude-code');
    final l = currentAppLocalizations;

    expect(find.text(l.panelAgentDeviceCodeSwitch), findsNothing);
    expect(find.text(l.panelAgentStepPaste), findsOneWidget);
    expect(find.text(l.panelAgentStepEnter), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, l.panelAccountSignIn));
    await tester.pump();
    expect(commands, ['claude auth login']);
  });

  testWidgets('a sign-in nobody finishes is not asked about forever', (
    tester,
  ) async {
    await open(tester, 'codex');
    final l = currentAppLocalizations;
    await tester.tap(find.widgetWithText(FilledButton, l.panelAccountSignIn));
    await tester.pump();

    for (var i = 0; i < 205; i++) {
      await tester.pump(_look);
    }
    final given = looks();
    await tester.pump(_look * 3);
    expect(looks(), given);
    expect(find.text(l.panelAgentWaiting), findsNothing);
  });

  testWidgets('an agent that would not say offers to sign in all the same', (
    tester,
  ) async {
    changeAgent('codex', (agent) => agent.copyWith(signedIn: null));
    await open(tester, 'codex');
    final l = currentAppLocalizations;

    expect(find.text(l.panelAgentUnknown), findsOneWidget);
    await tester.tap(find.text(l.panelAccountSignIn));
    await tester.pump();
    expect(commands, ['codex login --device-auth']);
  });

  testWidgets('signing out asks first', (tester) async {
    await open(tester, 'claude-code');
    final l = currentAppLocalizations;

    await tester.tap(find.text(l.panelAccountSignOut));
    await tester.pumpAndSettle();
    expect(
      find.text(l.panelAgentSignOutConfirm('Claude Code')),
      findsOneWidget,
    );
    await tapDialogButton(tester, l.cancel);
    expect(commands, isEmpty);

    await tester.tap(find.text(l.panelAccountSignOut));
    await tester.pumpAndSettle();
    await tapDialogButton(tester, l.panelAccountSignOut);
    expect(commands, ['claude auth logout']);

    changeAgent(
      'claude-code',
      (agent) => agent.copyWith(signedIn: false, account: '', plan: ''),
    );
    await tester.pump(_look);
    await tester.pumpAndSettle();
    expect(find.text(l.panelAgentSignInTitle), findsOneWidget);
    expect(find.text(l.panelAgentSignedOutDone('Claude Code')), findsOneWidget);
  });

  testWidgets('updates in the terminal and shows the new version', (
    tester,
  ) async {
    await open(tester, 'claude-code');
    final l = currentAppLocalizations;

    await tester.tap(find.text(l.update));
    await tester.pump();
    expect(commands, ['claude update']);

    changeAgent('claude-code', (agent) => agent.copyWith(version: '9.9.9'));
    await tester.pump(_look);
    await tester.pumpAndSettle();
    expect(find.text('9.9.9'), findsOneWidget);
  });

  testWidgets('switches the model and back to the default', (tester) async {
    await open(tester, 'claude-code');
    final l = currentAppLocalizations;

    Future<void> pick(String label) async {
      await tester.tap(find.text(l.panelAgentModel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await pick('Opus');
    expect(panels.bodies['setCodingAgentModel claude-code'], {'model': 'opus'});
    expect(find.text('Opus'), findsOneWidget);
    expect(find.text(l.panelAgentModelSaved('Opus')), findsOneWidget);

    await pick(l.defaultText);
    expect(panels.bodies['setCodingAgentModel claude-code'], {'model': ''});
  });

  testWidgets('says how to switch a model the panel cannot', (tester) async {
    await open(tester, 'claude-code');
    final l = currentAppLocalizations;
    panels.nextChangeFailure = const PanelException(
      status: 409,
      code: 'conflict',
      message: 'not in a state that allows this',
      field: 'state',
    );

    await tester.tap(find.text(l.panelAgentModel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Haiku'));
    await tester.pumpAndSettle();

    expect(find.text(l.panelAgentModelRefused), findsOneWidget);
    expect(find.text('Haiku'), findsNothing);
  });

  testWidgets('names Codex models in words and lists one it was given', (
    tester,
  ) async {
    changeAgent(
      'codex',
      (agent) => agent.copyWith(
        signedIn: true,
        model: 'my-own-model',
        models: ['gpt-6.3-astra', 'gpt-6-luna'],
      ),
    );
    await open(tester, 'codex', size: const Size(375, 812));
    final l = currentAppLocalizations;

    await tester.tap(find.text(l.panelAgentModel));
    await tester.pumpAndSettle();
    expect(find.text('GPT-6.3 Astra'), findsOneWidget);
    expect(find.text('GPT-6 Luna'), findsOneWidget);
    expect(find.text(l.panelAgentModelRepeat), findsOneWidget);
    expect(find.text('my-own-model'), findsNWidgets(2));
  });
}
