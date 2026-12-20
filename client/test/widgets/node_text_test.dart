import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/node_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/glyph_finders.dart';

const _style = TextStyle(fontSize: 15, color: Color(0xFF1B2738));

Future<void> _pump(WidgetTester tester, String Function(String) message) {
  return tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: NodeText(
        message: message,
        name: 'Tokyo hy2',
        type: 'Hysteria2',
        style: _style,
      ),
    ),
  );
}

void main() {
  testWidgets('sets the glyph before the name where the message puts it', (
    tester,
  ) async {
    await _pump(tester, (name) => 'UDP は $name 経由');

    final text = tester.widget<RichText>(find.byType(RichText).first).text;
    expect(text.toPlainText(), 'UDP は \u{FFFC}Tokyo hy2 経由');
    expect(find.byGlyph(ProtocolGlyphs.hysteria2), findsOneWidget);
  });

  testWidgets('a message that does not name the node stays plain text', (
    tester,
  ) async {
    await _pump(tester, (_) => 'UDP');

    expect(find.text('UDP'), findsOneWidget);
    expect(find.byGlyph(ProtocolGlyphs.hysteria2), findsNothing);
  });
}
