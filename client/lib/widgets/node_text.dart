import 'package:fl_clash/ui/icons/icons.dart';
import 'package:flutter/widgets.dart';

/// A [message] naming a node, with the glyph of the node's protocol set before
/// the name wherever the translation places it.
class NodeText extends StatelessWidget {
  const NodeText({
    super.key,
    required this.message,
    required this.name,
    required this.type,
    required this.style,
  });

  final String Function(String name) message;
  final String name;
  final String type;
  final TextStyle style;

  static const _slot = '\u{E000}';

  @override
  Widget build(BuildContext context) {
    final parts = message(_slot).split(_slot);
    if (parts.length != 2) {
      return Text(message(name), style: style);
    }
    final side = style.fontSize! * 1.2;
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: parts.first),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: side / 4),
              child: GlyphIcon(
                ProtocolGlyphs.of(type),
                size: side,
                color: style.color,
              ),
            ),
          ),
          TextSpan(text: '$name${parts.last}'),
        ],
      ),
    );
  }
}
