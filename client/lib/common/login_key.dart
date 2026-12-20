import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/print.dart';
import 'package:fl_clash/common/system.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter/services.dart';

/// A login key as it is made: [privateKey] is the raw Ed25519 key, or for a
/// hardware key the blob only this Mac's Secure Enclave can use.
typedef LoginKeyPair = ({String publicKey, String privateKey});

/// The owner dismissed the Touch ID or password prompt.
class LoginKeyCancelledException implements Exception {
  const LoginKeyCancelledException();

  @override
  String toString() => 'LoginKeyCancelledException';
}

class LoginKeyException implements Exception {
  const LoginKeyException(this.code, [this.message = '']);

  /// `denied` when the owner could not be confirmed, otherwise `failed`.
  final String code;
  final String message;

  @override
  String toString() => 'LoginKeyException($code)';
}

/// Signs panel logins on this device, for now only on macOS.
abstract interface class LoginKeys {
  Future<bool> hardwareAvailable();

  Future<LoginKeyPair> create({required bool hardware});

  /// A hardware key asks its owner first, with [reason] in the prompt.
  Future<String> sign({
    required bool hardware,
    required String privateKey,
    required String message,
    required String reason,
  });
}

LoginKeys? platformLoginKeys() =>
    system.isMacOS ? const MacosLoginKeys() : null;

class MacosLoginKeys implements LoginKeys {
  const MacosLoginKeys();

  static const _channel = MethodChannel('$packageName/login_key');

  Future<T> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      final value = await _channel.invokeMethod<T>(method, args);
      if (value == null) {
        throw LoginKeyException('failed', '$method answered nothing');
      }
      return value;
    } on PlatformException catch (e) {
      if (e.code == 'cancelled') {
        throw const LoginKeyCancelledException();
      }
      throw LoginKeyException(e.code, e.message ?? '');
    }
  }

  @override
  Future<bool> hardwareAvailable() async {
    try {
      return await _invoke<bool>('hardwareAvailable');
    } on Exception {
      return false;
    }
  }

  @override
  Future<LoginKeyPair> create({required bool hardware}) async {
    final pair = await _invoke<Map<Object?, Object?>>('create', {
      'hardware': hardware,
    });
    final publicKey = pair['publicKey'];
    final privateKey = pair['privateKey'];
    if (publicKey is! String || privateKey is! String) {
      throw const LoginKeyException('failed', 'create answered no key');
    }
    return (publicKey: publicKey, privateKey: privateKey);
  }

  @override
  Future<String> sign({
    required bool hardware,
    required String privateKey,
    required String message,
    required String reason,
  }) => _invoke<String>('sign', {
    'hardware': hardware,
    'privateKey': privateKey,
    'message': message,
    'reason': reason,
  });
}

/// A key this device cannot sign with throws [PanelKeyCannotSignException].
Future<String> signWithDeviceKey(
  LoginKeys keys,
  PanelDeviceKey key, {
  required bool hardware,
  required String message,
  required String reason,
}) async {
  try {
    return await keys.sign(
      hardware: hardware,
      privateKey: key.privateKey,
      message: message,
      reason: reason,
    );
  } on LoginKeyException catch (e) {
    if (e.code != 'failed') {
      rethrow;
    }
    commonPrint.log(
      'login key cannot sign: ${e.message}',
      logLevel: LogLevel.warning,
    );
    throw const PanelKeyCannotSignException();
  }
}

/// Signs in with [loginKey], and for a change with [hardwareKey] when there
/// is one; [reason] goes in the Touch ID prompt.
class DevicePanelKeyLogin implements PanelKeyLogin {
  const DevicePanelKeyLogin({
    required this.keys,
    required this.loginKey,
    required this.hardwareKey,
    required this.reason,
  });

  final LoginKeys keys;
  final PanelDeviceKey loginKey;
  final PanelDeviceKey? hardwareKey;
  final String Function() reason;

  PanelDeviceKey _keyFor({required bool write}) =>
      write ? hardwareKey ?? loginKey : loginKey;

  @override
  String publicKey({required bool write}) => _keyFor(write: write).publicKey;

  @override
  Future<String> sign(String message, {required bool write}) {
    final key = _keyFor(write: write);
    return signWithDeviceKey(
      keys,
      key,
      hardware: identical(key, hardwareKey),
      message: message,
      reason: reason(),
    );
  }
}
