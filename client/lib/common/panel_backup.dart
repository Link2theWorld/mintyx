import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:fl_clash/common/backup.dart';
import 'package:fl_clash/common/input_limits.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:path/path.dart';

const panelServersEntryName = 'panel_servers.json';
const panelPairingsEntryName = 'panel_pairings.json';

const _format = 1;
const _kdfName = 'argon2id';
const _kdfVersion = 19;
const _aeadName = 'xchacha20-poly1305';
const _aadLabel = 'myntra-panel-pairings';
const _saltLength = 16;
const _nonceLength = 24;
const _keyLength = 32;
const _macLength = 16;
const _maxCiphertextLength = 1 << 20;
const _maxDocumentLength = 2 << 20;
const _maxSecretLength = 16 << 10;
const _aead = DartXchacha20.poly1305Aead();
const _unreadableDocument = <String, Object?>{};
final _invalidUserChars = RegExp(r'[\s\x00-\x1f\x7f]');

/// Kept out of records and strings, so no log or error can carry it.
final class BackupPassword {
  BackupPassword(this._value);

  final String _value;

  @override
  String toString() => 'BackupPassword(redacted)';
}

final class PanelPairingsKdf {
  const PanelPairingsKdf({
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
  });

  static const standard = PanelPairingsKdf(
    memoryKiB: 65536,
    iterations: 3,
    parallelism: 4,
  );

  final int memoryKiB;
  final int iterations;
  final int parallelism;

  /// A backup is untrusted; past these a restore would stall or run dry.
  bool get isBounded =>
      parallelism >= 1 &&
      parallelism <= 8 &&
      iterations >= 1 &&
      iterations <= 16 &&
      memoryKiB >= 8 * parallelism &&
      memoryKiB <= 262144;
}

/// [secret] stays as [PanelSecrets.encode] wrote it, unknown fields and all.
final class PanelBackupEntry {
  const PanelBackupEntry({required this.server, required this.secret});

  final PanelServer server;
  final String secret;

  @override
  String toString() => 'PanelBackupEntry(${server.id})';
}

final class SealedPanelPairings {
  const SealedPanelPairings._({
    required this.kdf,
    required this.salt,
    required this.nonce,
    required this.ciphertext,
  });

  final PanelPairingsKdf kdf;
  final Uint8List salt;
  final Uint8List nonce;
  final Uint8List ciphertext;
}

enum PanelRestoreNotice { newer, unreadable, saveFailed }

final class PanelBackupContents {
  const PanelBackupContents({
    this.servers = const [],
    this.sealed,
    this.notices = const {},
  });

  static const empty = PanelBackupContents();

  final List<PanelServer> servers;
  final SealedPanelPairings? sealed;
  final Set<PanelRestoreNotice> notices;
}

typedef PanelNeedsPairing = ({PanelServer server, PanelPairingIssue issue});

/// [working], [needsPairing] and [unreachable] sort the servers a restore
/// added or refilled; [refilled] ones were here without a usable secret.
final class PanelRestoreReport {
  const PanelRestoreReport({
    this.added = 0,
    this.refilled = 0,
    this.replaced = 0,
    this.kept = 0,
    this.working = const [],
    this.needsPairing = const [],
    this.unreachable = const [],
    this.notices = const {},
  });

  static const none = PanelRestoreReport();

  final int added;
  final int refilled;
  final int replaced;
  final int kept;
  final List<PanelServer> working;
  final List<PanelNeedsPairing> needsPairing;
  final List<PanelServer> unreachable;
  final Set<PanelRestoreNotice> notices;
}

Future<Map<String, String>> buildPanelBackupDocuments({
  required List<PanelServer> servers,
  required List<PanelBackupEntry> entries,
  required BackupPassword? password,
  required PanelPairingsKdf kdf,
}) {
  if (servers.isEmpty) {
    return Future.value(const {});
  }
  return compute(
    _buildDocuments,
    _DocumentsRequest(
      servers: servers,
      entries: entries,
      password: password,
      kdf: kdf,
    ),
  );
}

Future<PanelBackupContents> readPanelBackup(String stagingDirPath) =>
    compute(_readContents, stagingDirPath);

/// Throws [BackupException]: [BackupFailure.wrongPassword] when [password]
/// does not open [sealed], [BackupFailure.invalid] when it fails otherwise.
Future<List<PanelBackupEntry>> openPanelPairings(
  SealedPanelPairings sealed,
  BackupPassword password,
) => compute(_open, _OpenRequest(sealed, password));

@visibleForTesting
Future<SecretKey> derivePanelPairingsKey(
  BackupPassword password,
  List<int> salt,
  PanelPairingsKdf kdf,
) {
  assert(
    BindingBase.debugBindingType() == null,
    'Argon2id would stall the UI isolate; run it through compute',
  );
  return DartArgon2id(
    parallelism: kdf.parallelism,
    memory: kdf.memoryKiB,
    iterations: kdf.iterations,
    hashLength: _keyLength,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password._value)), nonce: salt);
}

final class _DocumentsRequest {
  const _DocumentsRequest({
    required this.servers,
    required this.entries,
    required this.password,
    required this.kdf,
  });

  final List<PanelServer> servers;
  final List<PanelBackupEntry> entries;
  final BackupPassword? password;
  final PanelPairingsKdf kdf;
}

final class _OpenRequest {
  const _OpenRequest(this.sealed, this.password);

  final SealedPanelPairings sealed;
  final BackupPassword password;
}

Future<Map<String, String>> _buildDocuments(_DocumentsRequest request) async {
  final password = request.password;
  return {
    panelServersEntryName: json.encode({
      'format': _format,
      'servers': [for (final server in request.servers) server.toJson()],
    }),
    if (password != null && request.entries.isNotEmpty)
      panelPairingsEntryName: await _seal(
        request.entries,
        password,
        request.kdf,
      ),
  };
}

Future<String> _seal(
  List<PanelBackupEntry> entries,
  BackupPassword password,
  PanelPairingsKdf kdf,
) async {
  final random = Random.secure();
  final salt = _randomBytes(random, _saltLength);
  final nonce = _randomBytes(random, _nonceLength);
  final plaintext = utf8.encode(
    json.encode({
      'servers': [
        for (final entry in entries)
          {'server': entry.server.toJson(), 'secret': entry.secret},
      ],
    }),
  );
  final box = await _aead.encrypt(
    plaintext,
    secretKey: await derivePanelPairingsKey(password, salt, kdf),
    nonce: nonce,
    aad: _aad(kdf, salt, nonce),
  );
  return json.encode({
    'format': _format,
    'kdf': {
      'name': _kdfName,
      'version': _kdfVersion,
      'memoryKiB': kdf.memoryKiB,
      'iterations': kdf.iterations,
      'parallelism': kdf.parallelism,
      'salt': base64.encode(salt),
    },
    'aead': {'name': _aeadName, 'nonce': base64.encode(nonce)},
    'ciphertext': base64.encode(box.concatenation(nonce: false)),
  });
}

Future<List<PanelBackupEntry>> _open(_OpenRequest request) async {
  final sealed = request.sealed;
  final cut = sealed.ciphertext.length - _macLength;
  final List<int> plaintext;
  try {
    plaintext = await _aead.decrypt(
      SecretBox(
        Uint8List.sublistView(sealed.ciphertext, 0, cut),
        nonce: sealed.nonce,
        mac: Mac(Uint8List.sublistView(sealed.ciphertext, cut)),
      ),
      secretKey: await derivePanelPairingsKey(
        request.password,
        sealed.salt,
        sealed.kdf,
      ),
      aad: _aad(sealed.kdf, sealed.salt, sealed.nonce),
    );
  } on SecretBoxAuthenticationError {
    throw const BackupException(BackupFailure.wrongPassword);
  } catch (_) {
    throw const BackupException(BackupFailure.invalid);
  }
  final items = switch (_decodeJson(plaintext)) {
    {'servers': final List<Object?> items} => items,
    _ => const <Object?>[],
  };
  return [for (final item in items) ?_entryFrom(item)];
}

Future<PanelBackupContents> _readContents(String stagingDirPath) async {
  final servers = await _readDocument(
    join(stagingDirPath, panelServersEntryName),
  );
  final pairings = await _readDocument(
    join(stagingDirPath, panelPairingsEntryName),
  );
  if (servers == null && pairings == null) {
    return PanelBackupContents.empty;
  }
  if (_isNewer(servers) || _isNewer(pairings)) {
    return const PanelBackupContents(notices: {PanelRestoreNotice.newer});
  }
  final listed = switch (servers) {
    {'format': _format, 'servers': final List<Object?> items} => items,
    _ => null,
  };
  final restored = [
    for (final item in listed ?? const <Object?>[]) ?_serverFrom(item),
  ];
  final sealed = pairings == null ? null : _sealedFrom(pairings);
  final complete =
      (servers == null || listed?.length == restored.length) &&
      (pairings == null || sealed != null);
  return PanelBackupContents(
    servers: restored,
    sealed: sealed,
    notices: {if (!complete) PanelRestoreNotice.unreadable},
  );
}

Future<Object?> _readDocument(String path) async {
  final file = File(path);
  if (!await file.exists()) {
    return null;
  }
  try {
    if (await file.length() > _maxDocumentLength) {
      return _unreadableDocument;
    }
    return json.decode(await file.readAsString());
  } on Exception {
    return _unreadableDocument;
  }
}

bool _isNewer(Object? document) => switch (document) {
  {'format': final int format} => format > _format,
  _ => false,
};

SealedPanelPairings? _sealedFrom(Object document) {
  if (document case {
    'format': _format,
    'kdf': {
      'name': _kdfName,
      'version': _kdfVersion,
      'memoryKiB': final int memoryKiB,
      'iterations': final int iterations,
      'parallelism': final int parallelism,
      'salt': final String salt,
    },
    'aead': {'name': _aeadName, 'nonce': final String nonce},
    'ciphertext': final String ciphertext,
  }) {
    final kdf = PanelPairingsKdf(
      memoryKiB: memoryKiB,
      iterations: iterations,
      parallelism: parallelism,
    );
    final saltBytes = _base64(salt, _saltLength);
    final nonceBytes = _base64(nonce, _nonceLength);
    final cipherBytes = _base64(ciphertext, _maxCiphertextLength);
    if (kdf.isBounded &&
        saltBytes?.length == _saltLength &&
        nonceBytes?.length == _nonceLength &&
        cipherBytes != null &&
        cipherBytes.length > _macLength) {
      return SealedPanelPairings._(
        kdf: kdf,
        salt: saltBytes!,
        nonce: nonceBytes!,
        ciphertext: cipherBytes,
      );
    }
  }
  return null;
}

PanelBackupEntry? _entryFrom(Object? item) {
  if (item is! Map) {
    return null;
  }
  final server = _serverFrom(item['server']);
  final secret = item['secret'];
  if (server == null ||
      secret is! String ||
      secret.length > _maxSecretLength ||
      PanelSecrets.decode(secret) == null) {
    return null;
  }
  return PanelBackupEntry(server: server, secret: secret);
}

PanelServer? _serverFrom(Object? json) {
  if (json is! Map<String, Object?>) {
    return null;
  }
  final PanelServer server;
  try {
    server = PanelServer.fromJson(json);
  } catch (_) {
    return null;
  }
  if (!_isSound(server)) {
    return null;
  }
  return _isSoundGroup(server.group) ? server : server.copyWith(group: '');
}

bool _isSound(PanelServer server) {
  if (server.id.isEmpty || server.id.length > 64) {
    return false;
  }
  if (!server.isSsh) {
    return normalizePanelUrl(server.url) != null &&
        (server.fingerprint.isEmpty ||
            normalizeFingerprint(server.fingerprint) == server.fingerprint);
  }
  return normalizeSshHost(server.sshHost) != null &&
      server.sshPort >= 1 &&
      server.sshPort <= 65535 &&
      server.sshUser.isNotEmpty &&
      server.sshUser.length <= 256 &&
      !_invalidUserChars.hasMatch(server.sshUser) &&
      PinnedHostKey.tryParse(server.sshHostKey) != null &&
      PanelAddress.tryParse(server.panelAddress) != null;
}

/// Trimmed and within the characters the group dialog counts. The unit cap,
/// 16 to a character, fits the longest emoji and keeps one character from
/// carrying a megabyte of marks. Any other group is dropped, not the server.
bool _isSoundGroup(String group) =>
    group.length <= TextInputLimits.groupName * 16 &&
    group.trim() == group &&
    group.characters.length <= TextInputLimits.groupName;

Object? _decodeJson(List<int> bytes) {
  try {
    return json.decode(utf8.decode(bytes));
  } on FormatException {
    return null;
  }
}

Uint8List? _base64(String value, int maxLength) {
  if (value.length > (maxLength + 2) ~/ 3 * 4) {
    return null;
  }
  try {
    final bytes = base64.decode(value);
    return bytes.length <= maxLength ? bytes : null;
  } on FormatException {
    return null;
  }
}

Uint8List _randomBytes(Random random, int length) =>
    Uint8List.fromList([for (var i = 0; i < length; i++) random.nextInt(256)]);

List<int> _aad(PanelPairingsKdf kdf, List<int> salt, List<int> nonce) =>
    utf8.encode(
      [
        _aadLabel,
        _format,
        _kdfName,
        _kdfVersion,
        kdf.memoryKiB,
        kdf.iterations,
        kdf.parallelism,
        base64.encode(salt),
        _aeadName,
        base64.encode(nonce),
      ].join('|'),
    );
