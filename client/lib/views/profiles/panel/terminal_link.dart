import 'package:xterm2/xterm.dart';

final _address = RegExp(r'''https?://[^\s<>"'`]+''');
final _punctuation = RegExp(r'[.,;:!?)\]}]+$');

/// The web address under [cell], whole even where the terminal wrapped it.
Uri? terminalLinkAt(Terminal terminal, CellOffset cell) {
  final lines = terminal.buffer.lines;
  if (cell.y < 0 || cell.y >= lines.length) {
    return null;
  }
  var y = cell.y;
  while (y > 0 && lines[y].isWrapped) {
    y--;
  }
  final text = StringBuffer();
  var at = 0;
  do {
    if (y == cell.y) {
      at = text.length + lines[y].getText(0, cell.x).length;
    }
    text.write(lines[y].getText());
    y++;
  } while (y < lines.length && lines[y].isWrapped);
  for (final match in _address.allMatches('$text')) {
    final address = match[0]!.replaceFirst(_punctuation, '');
    if (at >= match.start && at < match.start + address.length) {
      return Uri.tryParse(address);
    }
  }
  return null;
}
