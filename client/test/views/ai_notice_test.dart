import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/views/ai_notice.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('a press on the notice gives its reasons', (tester) async {
    await tester.pumpWidget(
      const TestApp(
        locale: Locale('zh'),
        child: Center(child: AiNotice()),
      ),
    );

    final l10n = currentAppLocalizations;
    expect(find.text(l10n.aiOnAndroid), findsOneWidget);
    expect(find.textContaining(l10n.aiOnAndroidDesc), findsNothing);

    await tester.tap(find.byType(AiNotice));
    await tester.pumpAndSettle();
    expect(find.textContaining(l10n.aiOnAndroidDesc), findsOneWidget);
  });

  testWidgets('the card spells the reasons out', (tester) async {
    await tester.pumpWidget(
      const TestApp(locale: Locale('zh'), child: AiNoticeCard()),
    );

    expect(find.text(currentAppLocalizations.aiOnAndroidDesc), findsOneWidget);
  });
}
