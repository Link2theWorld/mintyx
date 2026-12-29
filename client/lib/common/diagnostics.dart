import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fl_clash/common/cidr.dart';

const diagnosticsSummaryName = 'summary.txt';
const diagnosticsLogsName = 'logs.txt';

final _secret = RegExp(
  r'''("?)\b(password|passwd|token|secret|private[-_]?key|auth-str|psk|uuid)\1(\s*[:=]\s*)("[^"]*"|[^\s,}]+)''',
  caseSensitive: false,
);
final _url = RegExp(
  r'''\b([a-zA-Z][a-zA-Z0-9+.-]*)://([^\s/?#"'<>]+)([^\s"'<>]*)''',
);
final _uuid = RegExp(
  r'\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b',
);
final _ipv4 = RegExp(r'\b\d{1,3}(?:\.\d{1,3}){3}\b');
final _ipv6 = RegExp(r'[0-9a-fA-F]*:[0-9a-fA-F:.]*:[0-9a-fA-F:.]*');
final _panelToken = RegExp(r'mtx_[A-Za-z0-9_-]+');
final _privateKeyBlock = RegExp(
  r'-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----',
);
final _privateKeyTail = RegExp(r'-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*');

/// Redacts Mintyx panel tokens and PEM private keys from logs and exports.
String redactPanelTokens(String text) {
  var result = text;
  if (result.contains('PRIVATE KEY-----')) {
    result = result
        .replaceAll(_privateKeyBlock, '<private-key>')
        .replaceAll(_privateKeyTail, '<private-key>');
  }
  if (result.contains('mtx_')) {
    result = result.replaceAll(_panelToken, 'mtx_…');
  }
  return result;
}

/// Domains stay, since a support request needs them.
String redactDiagnostics(String text, {String? home}) {
  var result = text;
  if (home != null && home.isNotEmpty) {
    for (final path in {home, home.replaceAll(r'\', '/')}) {
      result = result.replaceAll(
        RegExp(RegExp.escape(path), caseSensitive: false),
        '~',
      );
    }
  }
  result = redactPanelTokens(result)
      .replaceAllMapped(_url, (m) {
        final host = m[2]!.substring(m[2]!.lastIndexOf('@') + 1);
        return '${m[1]}://$host${m[3]!.isEmpty ? '' : '/…'}';
      })
      .replaceAllMapped(
        _secret,
        (m) => '${m[1]}${m[2]}${m[1]}${m[3]}<redacted>',
      )
      .replaceAll(_uuid, '<uuid>')
      .replaceAllMapped(_ipv4, (m) => _redactedAddress(m[0]!))
      .replaceAllMapped(_ipv6, (m) => _redactedAddress(m[0]!));
  return result;
}

String _redactedAddress(String candidate) {
  final address = InternetAddress.tryParse(candidate);
  if (address == null || _keepsAddress(address)) return candidate;
  return '<ip>';
}

bool _keepsAddress(InternetAddress address) {
  if (address.isLoopback) return true;
  final bytes = address.rawAddress;
  if (address.type == InternetAddressType.IPv4) {
    final isFakeIp =
        cidrHolds(fakeIpRange, address) ||
        (bytes[0] == 198 && (bytes[1] == 18 || bytes[1] == 19));
    return isFakeIp || bytes.every((byte) => byte == 0);
  }
  return bytes.every((byte) => byte == 0);
}

/// Run it through `compute`: redacting a full log buffer outlasts a frame.
Uint8List diagnosticsArchive(
  ({String summary, String logs, String? home}) input,
) {
  String redact(String text) => redactDiagnostics(text, home: input.home);
  final archive = Archive()
    ..addFile(ArchiveFile.string(diagnosticsSummaryName, redact(input.summary)))
    ..addFile(ArchiveFile.string(diagnosticsLogsName, redact(input.logs)));
  return ZipEncoder().encodeBytes(archive);
}
