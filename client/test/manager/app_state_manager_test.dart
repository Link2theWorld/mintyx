import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/root_certificates.dart';
import 'package:fl_clash/common/system_identity.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/manager/app_manager.dart';
import 'package:fl_clash/providers/fingerprint.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_identity.dart';
import '../helpers/preferences.dart';
import '../helpers/test_app.dart';

final _running = NotifierProvider<_Running, bool>(_Running.new);

class _Running extends Notifier<bool> {
  @override
  bool build() => false;

  void change({required bool to}) => state = to;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(mockPreferences);

  Future<ProviderContainer> open(
    WidgetTester tester,
    SystemIdentity identity,
  ) async {
    await tester.pumpWidget(
      TestApp(
        locale: const Locale('en'),
        overrides: [
          isStartProvider.overrideWith((ref) => ref.watch(_running)),
          iconSetsProvider.overrideWithBuild((_, _) => const Stream.empty()),
          systemIdentityHostProvider.overrideWithValue(
            FakeIdentityHost(identity),
          ),
        ],
        child: const AppStateManager(child: SizedBox()),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(AppStateManager)),
    );
  }

  Future<void> start(WidgetTester tester, ProviderContainer container) async {
    container.read(_running.notifier).change(to: false);
    await tester.pumpAndSettle();
    container.read(_running.notifier).change(to: true);
    await tester.pumpAndSettle();
  }

  Finder alert() => find.text(currentAppLocalizations.fingerprintRootAlert);

  testWidgets('a start warns once of the academic channel', (tester) async {
    final container = await open(
      tester,
      const SystemIdentity(
        rootCertificates: [
          RootCertificate(
            id: '1',
            name: 'Scholar Root CA v1',
            isForWeb: true,
            isShared: true,
          ),
        ],
      ),
    );
    expect(alert(), findsNothing);

    await start(tester, container);
    expect(alert(), findsOneWidget);
    await tester.tap(find.text(currentAppLocalizations.view));
    await tester.pumpAndSettle();
    expect(container.read(currentPageLabelProvider), PageLabel.fingerprint);

    await start(tester, container);
    expect(alert(), findsNothing);
  });

  testWidgets('any other certificate starts without a word', (tester) async {
    final container = await open(
      tester,
      const SystemIdentity(
        rootCertificates: [
          RootCertificate(
            id: '1',
            name: 'Ad blocker',
            isForWeb: true,
            isShared: true,
          ),
        ],
      ),
    );
    await start(tester, container);
    expect(alert(), findsNothing);
  });
}
