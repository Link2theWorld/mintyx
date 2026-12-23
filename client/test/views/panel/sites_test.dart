import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/software/sites.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../helpers/fake_panel.dart';
import '../../helpers/glyph_finders.dart';
import 'ops_harness.dart';

PanelApp _app(String id, {String status = 'running'}) => PanelApp(
  id: id,
  category: 'web',
  ports: const [80],
  service: true,
  installed: true,
  version: '1.24.0',
  status: status,
);

const _running = PanelSites(supported: true, installed: true, running: true);

const _encrypted = PanelSite(
  id: 'xn--9krq6q.example.com-8443',
  domains: ['xn--9krq6q.example.com'],
  ports: [80, 8443],
  https: true,
  kind: 'proxy',
  target: 'http://127.0.0.1:3000',
  managed: true,
);

void main() {
  late FakePanels panels;
  late AppLocalizations l;
  final opened = <Uri>[];

  setUp(() {
    panels = FakePanels()..sites['caddy'] = _running;
    opened.clear();
    launchPanelSite = (uri) async {
      opened.add(uri);
      return true;
    };
  });

  tearDown(() => launchPanelSite = launchUrl);

  Future<void> pumpSites(
    WidgetTester tester,
    String server, {
    String status = 'running',
    Size size = const Size(760, 1000),
  }) async {
    panels.apps = PanelApps(
      supported: true,
      apps: [_app(server, status: status)],
    );
    await pumpOpsPage(
      tester,
      panels,
      PanelSitesWindow(serverId: 'tokyo', server: server),
      size: size,
    );
    l = currentAppLocalizations;
  }

  Finder card(String text) => find.ancestor(
    of: find.textContaining(text, findRichText: true),
    matching: find.byType(Card),
  );

  Finder action(String cardText, String tooltip) => find.descendant(
    of: card(cardText),
    matching: find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == tooltip,
    ),
  );

  bool isEnabled(WidgetTester tester, Finder finder) =>
      tester.widget<IconButton>(finder).onPressed != null;

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.ancestor(of: find.text(label), matching: find.byType(FormRow)),
    matching: find.byType(EditableText),
  );

  Future<void> fill(WidgetTester tester, Map<String, String> fields) async {
    for (final MapEntry(key: label, value: text) in fields.entries) {
      await tester.enterText(field(label), text);
    }
    await tester.pumpAndSettle();
  }

  Future<void> add(WidgetTester tester, String kind) async {
    await tap(tester, find.text(l.panelSiteAdd));
    await tap(tester, find.text(kind));
  }

  /// A sheet's first page confirms from its foot, a page pushed over it from
  /// its bar.
  Finder confirmation(String label) {
    final foot = find.widgetWithText(TextButton, label);
    return foot.evaluate().isEmpty ? find.byTooltip(label) : foot;
  }

  Future<void> save(WidgetTester tester) => tap(tester, confirmation(l.save));

  List<String> changes() => panels.bodies.keys.toList();

  Map<String, Object?>? sent(String call) =>
      panels.bodies.entries
              .where((made) => made.key.startsWith(call))
              .firstOrNull
              ?.value
          as Map<String, Object?>?;

  group('the list', () {
    testWidgets('says where each website comes from', (tester) async {
      await pumpSites(tester, 'nginx');

      expect(card('blog.example.com'), findsOneWidget);
      expect(find.text(l.panelSiteToPort(8080)), findsOneWidget);
      expect(find.text(l.panelSiteFromFolder('/var/www/使用说明')), findsOneWidget);
      expect(find.text('/etc/nginx/sites-enabled/default'), findsOneWidget);
      expect(card(l.panelSiteAnyDomain), findsOneWidget);
      expect(find.byGlyph(AppGlyphs.lock), findsNothing);
    });

    testWidgets('only shows a website written by hand', (tester) async {
      await pumpSites(tester, 'nginx');

      expect(action('blog.example.com', l.edit), findsOneWidget);
      expect(action('blog.example.com', l.delete), findsOneWidget);
      expect(find.text(l.panelSiteHandmade), findsOneWidget);
      expect(action(l.panelSiteAnyDomain, l.edit), findsNothing);
      expect(action(l.panelSiteAnyDomain, l.delete), findsNothing);

      await tap(tester, action(l.panelSiteAnyDomain, l.openInBrowser));
      expect(opened, [Uri.parse('http://tokyo.example.com')]);
    });

    testWidgets('locks an encrypted website and spells its name', (
      tester,
    ) async {
      panels.sites['caddy'] = _running.copyWith(sites: [_encrypted]);
      await pumpSites(tester, 'caddy');

      expect(card('博客.example.com:8443'), findsOneWidget);
      expect(find.byGlyph(AppGlyphs.lock), findsOneWidget);
      await tap(tester, action('博客.example.com', l.openInBrowser));
      expect(opened, [Uri.parse('https://xn--9krq6q.example.com:8443')]);
    });

    testWidgets('offers the first website', (tester) async {
      await pumpSites(tester, 'caddy');

      expect(find.text(l.panelSiteEmpty), findsOneWidget);
      await tap(tester, find.text(l.panelSiteAdd));
      expect(find.text(l.panelSiteKindProxy), findsOneWidget);
      expect(find.text(l.panelSiteKindStatic), findsOneWidget);
    });

    testWidgets('fits a phone', (tester) async {
      panels.sites['caddy'] = _running.copyWith(
        sites: [
          _encrypted,
          _encrypted.copyWith(
            id: 'long',
            domains: ['a-rather-long-name.of-a-website.example.com'],
          ),
        ],
      );
      await pumpSites(tester, 'caddy', size: const Size(375, 812));
      await tap(tester, action('博客.example.com', l.edit));
      expect(find.text(l.panelSiteEdit), findsOneWidget);
      await save(tester);
      await tap(tester, find.text(l.overview));

      expect(tester.takeException(), isNull);
    });
  });

  group('while the server is stopped', () {
    setUp(() {
      panels.sites['nginx'] = panels.sites['nginx']!.copyWith(running: false);
    });

    testWidgets('websites show and can be deleted', (tester) async {
      await pumpSites(tester, 'nginx', status: 'stopped');

      expect(find.text(l.panelSiteStoppedTip), findsOneWidget);
      final buttons = [
        for (final tooltip in [l.openInBrowser, l.edit, l.delete])
          isEnabled(tester, action('blog.example.com', tooltip)),
      ];
      expect(buttons, [false, false, true]);
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text(l.panelSiteAdd),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );

      await tap(tester, action('blog.example.com', l.delete));
      expect(
        find.textContaining(l.panelSiteDeleteTip('blog.example.com')),
        findsOneWidget,
      );
      await tapDialogButton(tester, l.delete);

      expect(changes(), contains('deleteSite nginx blog.example.com-80'));
      expect(card('blog.example.com'), findsNothing);
      expect(card('docs.example.com'), findsOneWidget);
    });
  });

  testWidgets('a website is gone at once, before the list comes again', (
    tester,
  ) async {
    await pumpSites(tester, 'nginx');
    final again = panels.gates['Tokyo sites nginx'] = Completer<void>();

    for (final name in ['blog.example.com', 'docs.example.com']) {
      await tester.tap(action(name, l.delete));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, l.delete));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    expect(card('blog.example.com'), findsNothing);
    expect(card('docs.example.com'), findsNothing);
    again.complete();
    await tester.pumpAndSettle();
    expect(card('docs.example.com'), findsNothing);
  });

  testWidgets('keeps a website when the deletion is not confirmed', (
    tester,
  ) async {
    await pumpSites(tester, 'nginx');

    await tap(tester, action('blog.example.com', l.delete));
    await tapDialogButton(tester, l.cancel);

    expect(changes(), isEmpty);
    expect(card('blog.example.com'), findsOneWidget);
  });

  group('adding', () {
    testWidgets('a service takes only its port', (tester) async {
      await pumpSites(tester, 'nginx');
      await add(tester, l.panelSiteKindProxy);
      expect(find.byType(Switch), findsNothing);

      await fill(tester, {
        l.domain: 'https://博客.example.com/',
        l.panelSiteTarget: '3000',
      });
      expect(find.text('http://博客.example.com'), findsOneWidget);
      expect(find.text(l.panelSiteToPort(3000)), findsOneWidget);
      await save(tester);

      expect(sent('createSite nginx'), {
        'domain': 'xn--9krq6q.example.com',
        'port': 80,
        'kind': 'proxy',
        'target': 'http://127.0.0.1:3000',
        'https': false,
      });
      expect(find.byType(FormPage), findsNothing);
      expect(card('博客.example.com'), findsOneWidget);
    });

    testWidgets('a folder can be picked', (tester) async {
      await pumpSites(tester, 'nginx');
      await add(tester, l.panelSiteKindStatic);
      await fill(tester, {l.domain: 'help.example.com'});

      await tap(tester, find.widgetWithGlyph(IconButton, AppGlyphs.folder));
      await tap(tester, find.text('使用说明'));
      await tap(tester, confirmation(l.panelSiteFolderUse));
      await save(tester);

      expect(sent('createSite nginx'), containsPair('kind', 'static'));
      expect(sent('createSite nginx'), containsPair('target', '/var/www/使用说明'));
    });

    testWidgets('picking starts from a folder that exists', (tester) async {
      panels.folders.remove('/var/www');
      await pumpSites(tester, 'nginx');
      await add(tester, l.panelSiteKindStatic);

      await tap(tester, find.widgetWithGlyph(IconButton, AppGlyphs.folder));

      expect(find.text('/var'), findsOneWidget);
      expect(confirmation(l.panelSiteFolderUse), findsOneWidget);
    });

    testWidgets('names the first thing wrong, and only when saving', (
      tester,
    ) async {
      await pumpSites(tester, 'caddy');
      await add(tester, l.panelSiteKindProxy);
      expect(find.byType(ErrorBanner), findsNothing);

      Future<void> refuses(Map<String, String> fields, String message) async {
        await fill(tester, fields);
        await save(tester);
        expect(find.text(message), findsOneWidget, reason: '$fields');
      }

      await refuses({}, l.panelDomainInvalid);
      await refuses({l.domain: 'my site'}, l.panelDomainInvalid);
      await tester.enterText(field(l.domain), 'blog.example.com');
      await tester.pumpAndSettle();
      expect(find.byType(ErrorBanner), findsNothing);
      await tester.enterText(field(l.panelSiteTarget), 'a b');
      await save(tester);
      expect(
        find.descendant(
          of: find.byType(ErrorBanner),
          matching: find.text(l.panelSiteTargetTip),
        ),
        findsOneWidget,
      );
      await refuses({l.panelSiteTarget: '80'}, l.panelSiteTargetSelf);
      await refuses({
        l.panelSiteTarget: '3000',
        l.panelSiteVisitorPort: '70000',
      }, l.panelLinePortInvalid);
      await refuses({l.panelSiteVisitorPort: '443'}, l.panelSitePort443);
      expect(changes(), isEmpty);
    });

    testWidgets('a folder needs its full path', (tester) async {
      await pumpSites(tester, 'nginx');
      await add(tester, l.panelSiteKindStatic);
      await fill(tester, {
        l.domain: 'blog.example.com',
        l.panelSiteFolder: 'var/www',
      });
      await save(tester);

      expect(find.text(l.panelSiteFolderTip), findsOneWidget);
      expect(changes(), isEmpty);
    });

    testWidgets('encryption uses 443, or 8443 when a line has it', (
      tester,
    ) async {
      for (final (port, lines) in [
        (443, const <PanelLine>[]),
        (
          8443,
          const [PanelLine(id: 1, name: 'Tokyo', protocol: 'vless', port: 443)],
        ),
      ]) {
        panels
          ..lines = lines
          ..bodies.clear()
          ..sites['caddy'] = _running;
        await pumpSites(tester, 'caddy');
        await add(tester, l.panelSiteKindProxy);
        await fill(tester, {
          l.domain: 'blog.example.com',
          l.panelSiteTarget: '3000',
          l.panelSiteVisitorPort: '80',
        });
        await tap(tester, find.byType(Switch));

        final suffix = port == 443 ? '' : ':8443';
        expect(find.text('https://blog.example.com$suffix'), findsOneWidget);
        expect(
          find.textContaining(l.panelSitePortLine(443, 'Tokyo')),
          port == 443 ? findsNothing : findsOneWidget,
        );
        await save(tester);

        expect(sent('createSite caddy'), containsPair('port', port));
        expect(sent('createSite caddy'), containsPair('https', true));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      }
    });

    testWidgets('a port in use is named with who has it', (tester) async {
      await pumpSites(tester, 'nginx');
      await add(tester, l.panelSiteKindProxy);
      await fill(tester, {
        l.domain: 'blog.example.org',
        l.panelSiteTarget: '3000',
      });
      panels.callFailures['createSite'] = const PanelException(
        status: 409,
        code: 'conflict',
        field: 'port',
        message: 'port 80/tcp is in use by caddy (Caddy)',
      );
      await save(tester);

      expect(
        find.textContaining(l.panelSitePortProgram(80, 'Caddy')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FormRow>(
              find.ancestor(
                of: find.text(l.panelSiteVisitorPort),
                matching: find.byType(FormRow),
              ),
            )
            .invalid,
        isTrue,
      );

      await fill(tester, {l.panelSiteVisitorPort: '8080'});
      expect(find.byType(ErrorBanner), findsNothing);
      await save(tester);
      expect(card('blog.example.org:8080'), findsOneWidget);
    });
  });

  testWidgets('a changed website goes by its new id', (tester) async {
    await pumpSites(tester, 'nginx');
    final again = Completer<void>();

    await tap(tester, action('blog.example.com', l.edit));
    expect(
      [
        for (final label in [
          l.domain,
          l.panelSiteTarget,
          l.panelSiteVisitorPort,
        ])
          tester.widget<EditableText>(field(label)).controller.text,
      ],
      ['blog.example.com', '8080', '80'],
    );
    await fill(tester, {l.domain: 'new.example.com'});
    panels.gates['Tokyo sites nginx'] = again;
    await tester.tap(confirmation(l.save));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(changes(), ['updateSite nginx blog.example.com-80']);
    expect(card('blog.example.com'), findsNothing);
    await tester.tap(action('new.example.com', l.delete));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.widgetWithText(TextButton, l.delete));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(changes().last, 'deleteSite nginx new.example.com-80');
    again.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('an encrypted website keeps its port when changed', (
    tester,
  ) async {
    panels.sites['caddy'] = _running.copyWith(sites: [_encrypted]);
    await pumpSites(tester, 'caddy');

    await tap(tester, action('博客.example.com', l.edit));
    await fill(tester, {l.panelSiteTarget: '4000'});
    await save(tester);

    expect(sent('updateSite caddy'), {
      'domain': 'xn--9krq6q.example.com',
      'port': 8443,
      'kind': 'proxy',
      'target': 'http://127.0.0.1:4000',
      'https': true,
    });
  });

  testWidgets('a website a certificate tool split in two goes as one', (
    tester,
  ) async {
    const secured = PanelSite(
      id: 'shop.example.com-80',
      domains: ['shop.example.com'],
      ports: [443],
      https: true,
      kind: 'proxy',
      target: 'http://127.0.0.1:3000',
      managed: true,
    );
    panels.sites['nginx'] = _running.copyWith(
      sites: [
        secured,
        secured.copyWith(ports: [80], https: false, kind: 'other', target: ''),
      ],
    );
    await pumpSites(tester, 'nginx');
    expect(tester.takeException(), isNull);
    expect(card('shop.example.com'), findsNWidgets(2));
    for (final at in [0, 1]) {
      expect(
        isEnabled(tester, action('shop.example.com', l.edit).at(at)),
        isFalse,
      );
    }

    panels.gates['Tokyo sites nginx'] = Completer<void>();
    await tester.tap(action('shop.example.com', l.delete).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, l.delete));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(card('shop.example.com'), findsNothing);
    panels.gates.remove('Tokyo sites nginx')!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('what the form cannot shorten goes back as it came', (
    tester,
  ) async {
    for (final site in [
      _encrypted.copyWith(target: 'http://localhost:3000'),
      _encrypted.copyWith(target: 'http://[::1]:3000'),
      _encrypted.copyWith(domains: ['xn--i-7iq.ws']),
    ]) {
      panels
        ..bodies.clear()
        ..sites['caddy'] = _running.copyWith(sites: [site]);
      await pumpSites(tester, 'caddy');
      await tap(tester, action('', l.edit));
      await save(tester);

      final body = sent('updateSite caddy');
      expect(body, containsPair('target', site.target));
      expect(body, containsPair('domain', site.domains.single));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }
  });

  testWidgets('a deletion can fail after the window closed', (tester) async {
    await pumpSites(tester, 'nginx');
    final gate = panels.gates['Tokyo deleteSite nginx blog.example.com-80'] =
        Completer<void>();
    panels.callFailures['deleteSite'] = const PanelException(status: 502);
    await tap(tester, action('blog.example.com', l.delete));
    await tester.tap(find.widgetWithText(TextButton, l.delete));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());

    gate.complete();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 10));
  });

  group('settings with an error', () {
    const output = 'nginx: [emerg] unexpected "}" in shop.conf:12';

    testWidgets('show what the check said', (tester) async {
      panels.sites['nginx'] = panels.sites['nginx']!.copyWith(
        configOk: false,
        configError: output,
      );
      await pumpSites(tester, 'nginx');

      expect(find.text(l.panelSiteConfigBroken), findsOneWidget);
      expect(find.text(output), findsOneWidget);
      expect(isEnabled(tester, action('blog.example.com', l.edit)), isTrue);
      await tap(tester, find.text(l.overview));
      expect(find.text(l.panelSiteCheckBad), findsOneWidget);
    });

    testWidgets('are not blamed for environment variables', (tester) async {
      panels.sites['caddy'] = _running.copyWith(
        sites: [_encrypted],
        configOk: false,
        configError: 'Caddyfile takes values from environment variables',
      );
      await pumpSites(tester, 'caddy');

      expect(find.text(l.panelSiteConfigEnv), findsOneWidget);
      expect(find.text(l.panelSiteConfigBroken), findsNothing);
      for (final tooltip in [l.edit, l.delete]) {
        expect(
          isEnabled(tester, action('博客.example.com', tooltip)),
          isFalse,
          reason: tooltip,
        );
      }
      await tap(tester, find.text(l.overview));
      expect(find.text(l.panelSiteCheck), findsNothing);
      await tap(tester, find.text(l.panelSiteReload));
      expect(changes(), isEmpty);
    });
  });

  group('the overview', () {
    testWidgets('counts websites and visits and reloads', (tester) async {
      await pumpSites(tester, 'nginx');
      await tap(tester, find.text(l.overview));

      expect(find.text(l.panelSiteCheckOk), findsOneWidget);
      expect(find.text(l.panelSiteVisits), findsOneWidget);
      final gate = panels.gates['Tokyo reloadSites nginx'] = Completer<void>();
      await tester.tap(find.text(l.panelSiteReload));
      await tester.pump();
      expect(find.byType(ActivityIndicator), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();

      expect(changes(), ['reloadSites nginx']);
      expect(find.text(l.panelSiteReloaded), findsOneWidget);
    });

    testWidgets('says why it could not reload', (tester) async {
      await pumpSites(tester, 'nginx');
      await tap(tester, find.text(l.overview));
      panels.callFailures['reloadSites'] = const PanelException(
        status: 400,
        code: 'invalid',
        field: 'config',
        message: 'nginx: [emerg]',
      );
      await tap(tester, find.text(l.panelSiteReload));

      expect(find.text(l.panelSiteConfigBroken), findsOneWidget);
      expect(find.text(l.panelSiteReloaded), findsNothing);
    });

    testWidgets('leaves visits out when the log has none', (tester) async {
      await pumpSites(tester, 'caddy');
      await tap(tester, find.text(l.overview));

      expect(find.text(l.panelSiteVisits), findsNothing);
    });
  });

  testWidgets('the log shows its last lines', (tester) async {
    await pumpSites(tester, 'nginx');
    await tap(tester, find.text(l.logs));

    expect(find.textContaining('/favicon.ico'), findsOneWidget);
  });
}
