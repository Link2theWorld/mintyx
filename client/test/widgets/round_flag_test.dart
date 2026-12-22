import 'package:fl_clash/widgets/round_flag.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  Future<(String, AlignmentGeometry)> flown(
    WidgetTester tester,
    String country,
  ) async {
    await tester.pumpWidget(
      TestApp(
        child: Center(child: RoundFlag(country: country, size: 40)),
      ),
    );
    final disc = find.byType(RoundFlag);
    final text = tester.widget<Text>(
      find.descendant(of: disc, matching: find.byType(Text)),
    );
    final box = tester.widget<OverflowBox>(
      find.descendant(of: disc, matching: find.byType(OverflowBox)),
    );
    return (text.data!, box.alignment);
  }

  testWidgets('a flag with its emblem in the corner is cut nearer to it', (
    tester,
  ) async {
    final (flag, alignment) = await flown(tester, 'TW');
    expect(flag, '🇹🇼');
    expect(alignment, isNot(Alignment.center));
  });

  testWidgets('mainland China shows a whole warning sign', (tester) async {
    expect(await flown(tester, 'CN'), ('⚠️', Alignment.center));
    final sign = tester.getSize(find.text('⚠️'));
    final disc = tester.getSize(find.byType(RoundFlag));
    expect(sign.height, lessThan(disc.height));
  });

  testWidgets('any other flag is cut from its middle', (tester) async {
    expect(await flown(tester, 'JP'), ('🇯🇵', Alignment.center));
  });
}
