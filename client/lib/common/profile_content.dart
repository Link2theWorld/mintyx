import 'dart:convert';
import 'dart:typed_data';

enum ProfileContentIssue { empty, webPage }

final class ProfileContentException implements Exception {
  final ProfileContentIssue issue;

  const ProfileContentException(this.issue);

  @override
  String toString() => 'ProfileContentException: ${issue.name}';
}

final _webPage = RegExp(
  r'^(?:(?:<\?xml[^>]*>|<!--(?:(?!-->).)*-->)\s*)*'
  r'<(?:!doctype\s+html|html|head|body)\b',
  caseSensitive: false,
  dotAll: true,
);

/// Why [bytes] are no profile at all: the Core takes an empty one as it is.
ProfileContentIssue? profileContentIssue(Uint8List bytes) {
  final text = utf8.decode(bytes, allowMalformed: true).trimLeft();
  if (text.isEmpty) return ProfileContentIssue.empty;
  return _webPage.hasMatch(text) ? ProfileContentIssue.webPage : null;
}
