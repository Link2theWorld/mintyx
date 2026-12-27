import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:fl_clash/common/concord_edition.dart';
import 'package:fl_clash/common/system.dart';
import 'package:flutter/foundation.dart';

/// The system's credential store, the only place a secret is written to.
abstract interface class SecretStore {
  Future<String?> read(String account);

  Future<void> write(String account, String secret);

  Future<void> delete(String account);
}

class SecretStoreException implements Exception {
  const SecretStoreException(this.operation, this.status);

  final String operation;
  final int status;

  /// The user turned down the prompt to unlock the store or allow the read:
  /// errSecUserCanceled and errSecAuthFailed, or libsecret's IS_LOCKED.
  bool get declined => switch (operation) {
    'SecItemCopyMatching' => status == -128 || status == -25293,
    'secret_password_lookupv_sync' => status == 2,
    _ => false,
  };

  @override
  String toString() => 'SecretStoreException: $operation failed ($status)';
}

const windowsCredentialMaxBlobSize = 2560;

SecretStore? platformSecretStore({String? service}) {
  if (system.isWindows) {
    return WindowsCredentialStore(service: service);
  }
  if (system.isMacOS) {
    return MacosKeychainStore(service: service);
  }
  return null;
}

SecretStore? profilePlatformSecretStore({String? service}) {
  final targetService = service ?? profileSecretStoreServiceName();
  if (system.isWindows) {
    return WindowsCredentialStore(service: targetService);
  }
  if (system.isMacOS) {
    return MacosKeychainStore(service: targetService);
  }
  if (system.isLinux) {
    return LinuxLibsecretStore.tryOpen(service: targetService);
  }
  return null;
}

@visibleForTesting
String windowsCredentialTarget(String account, {String? service}) =>
    '${service ?? secretStoreServiceName()}/$account';

class WindowsCredentialStore implements SecretStore {
  const WindowsCredentialStore({this.service});

  final String? service;

  String get effectiveService => service ?? secretStoreServiceName();

  @override
  Future<String?> read(String account) {
    final targetService = effectiveService;
    return Isolate.run(() => _WindowsCredentials.read(targetService, account));
  }

  @override
  Future<void> write(String account, String secret) {
    final targetService = effectiveService;
    return Isolate.run(
      () => _WindowsCredentials.write(targetService, account, secret),
    );
  }

  @override
  Future<void> delete(String account) {
    final targetService = effectiveService;
    return Isolate.run(
      () => _WindowsCredentials.delete(targetService, account),
    );
  }
}

final class _Credential extends Struct {
  @Uint32()
  external int flags;

  @Uint32()
  external int type;

  external Pointer<Utf16> targetName;

  external Pointer<Utf16> comment;

  @Uint32()
  external int lastWrittenLow;

  @Uint32()
  external int lastWrittenHigh;

  @Uint32()
  external int credentialBlobSize;

  external Pointer<Uint8> credentialBlob;

  @Uint32()
  external int persist;

  @Uint32()
  external int attributeCount;

  external Pointer<Void> attributes;

  external Pointer<Utf16> targetAlias;

  external Pointer<Utf16> userName;
}

abstract final class _WindowsCredentials {
  static const _typeGeneric = 1;
  static const _persistLocalMachine = 2;
  static const _errorNotFound = 1168;

  static DynamicLibrary get _advapi32 => DynamicLibrary.open('advapi32.dll');

  static String _target(String service, String account) => '$service/$account';

  static String? read(String service, String account) {
    final credRead = _advapi32
        .lookupFunction<
          Int32 Function(
            Pointer<Utf16>,
            Uint32,
            Uint32,
            Pointer<Pointer<_Credential>>,
          ),
          int Function(Pointer<Utf16>, int, int, Pointer<Pointer<_Credential>>)
        >('CredReadW');
    final credFree = _advapi32
        .lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
        >('CredFree');
    final lastError = DynamicLibrary.open('kernel32.dll')
        .lookupFunction<Uint32 Function(), int Function()>(
          'GetLastError',
          isLeaf: true,
        );
    return using((arena) {
      final out = arena<Pointer<_Credential>>();
      final target = _target(service, account).toNativeUtf16(allocator: arena);
      final ok = credRead(target, _typeGeneric, 0, out);
      if (ok == 0) {
        final error = lastError();
        // Zero is an error the runtime overwrote on the way here.
        if (error == _errorNotFound || error == 0) {
          return null;
        }
        throw SecretStoreException('CredRead', error);
      }
      try {
        final credential = out.value.ref;
        final bytes = credential.credentialBlob.asTypedList(
          credential.credentialBlobSize,
        );
        return utf8.decode(bytes);
      } finally {
        credFree(out.value.cast());
      }
    });
  }

  static void write(String service, String account, String secret) {
    final bytes = utf8.encode(secret);
    if (bytes.length > windowsCredentialMaxBlobSize) {
      throw const SecretStoreException('CredWrite', 1783);
    }
    final credWrite = _advapi32
        .lookupFunction<
          Int32 Function(Pointer<_Credential>, Uint32),
          int Function(Pointer<_Credential>, int)
        >('CredWriteW');
    using((arena) {
      final blob = bytes.isEmpty ? nullptr : arena<Uint8>(bytes.length);
      if (bytes.isNotEmpty) {
        blob.asTypedList(bytes.length).setAll(0, bytes);
      }
      final credential = arena<_Credential>();
      credential.ref
        ..type = _typeGeneric
        ..targetName = _target(service, account).toNativeUtf16(allocator: arena)
        ..credentialBlobSize = bytes.length
        ..credentialBlob = blob
        ..persist = _persistLocalMachine
        ..userName = service.toNativeUtf16(allocator: arena);
      final ok = credWrite(credential, 0);
      if (bytes.isNotEmpty) {
        blob.asTypedList(bytes.length).fillRange(0, bytes.length, 0);
      }
      if (ok == 0) {
        throw const SecretStoreException('CredWrite', 0);
      }
    });
  }

  static void delete(String service, String account) {
    final credDelete = _advapi32
        .lookupFunction<
          Int32 Function(Pointer<Utf16>, Uint32, Uint32),
          int Function(Pointer<Utf16>, int, int)
        >('CredDeleteW');
    using((arena) {
      credDelete(
        _target(service, account).toNativeUtf16(allocator: arena),
        _typeGeneric,
        0,
      );
    });
  }
}

class MacosKeychainStore implements SecretStore {
  const MacosKeychainStore({this.service});

  final String? service;

  String get effectiveService => service ?? secretStoreServiceName();

  @override
  Future<String?> read(String account) {
    final targetService = effectiveService;
    return Isolate.run(() => _Keychain.read(targetService, account));
  }

  @override
  Future<void> write(String account, String secret) {
    final targetService = effectiveService;
    return Isolate.run(() => _Keychain.write(targetService, account, secret));
  }

  @override
  Future<void> delete(String account) {
    final targetService = effectiveService;
    return Isolate.run(() => _Keychain.delete(targetService, account));
  }
}

typedef _CFRef = Pointer<Void>;

abstract final class _Keychain {
  static const _utf8Encoding = 0x08000100;
  static const _itemNotFound = -25300;
  static const _duplicateItem = -25299;

  static final _cf = DynamicLibrary.open(
    '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation',
  );
  static final _security = DynamicLibrary.open(
    '/System/Library/Frameworks/Security.framework/Security',
  );

  static final _release = _cf
      .lookupFunction<Void Function(_CFRef), void Function(_CFRef)>(
        'CFRelease',
      );
  static final _createString = _cf
      .lookupFunction<
        _CFRef Function(_CFRef, Pointer<Utf8>, Uint32),
        _CFRef Function(_CFRef, Pointer<Utf8>, int)
      >('CFStringCreateWithCString');
  static final _createData = _cf
      .lookupFunction<
        _CFRef Function(_CFRef, Pointer<Uint8>, IntPtr),
        _CFRef Function(_CFRef, Pointer<Uint8>, int)
      >('CFDataCreate');
  static final _dataLength = _cf
      .lookupFunction<IntPtr Function(_CFRef), int Function(_CFRef)>(
        'CFDataGetLength',
      );
  static final _dataBytes = _cf
      .lookupFunction<
        Pointer<Uint8> Function(_CFRef),
        Pointer<Uint8> Function(_CFRef)
      >('CFDataGetBytePtr');
  static final _createDictionary = _cf
      .lookupFunction<
        _CFRef Function(
          _CFRef,
          Pointer<_CFRef>,
          Pointer<_CFRef>,
          IntPtr,
          Pointer<Void>,
          Pointer<Void>,
        ),
        _CFRef Function(
          _CFRef,
          Pointer<_CFRef>,
          Pointer<_CFRef>,
          int,
          Pointer<Void>,
          Pointer<Void>,
        )
      >('CFDictionaryCreate');

  static final _add = _security
      .lookupFunction<
        Int32 Function(_CFRef, Pointer<_CFRef>),
        int Function(_CFRef, Pointer<_CFRef>)
      >('SecItemAdd');
  static final _copyMatching = _security
      .lookupFunction<
        Int32 Function(_CFRef, Pointer<_CFRef>),
        int Function(_CFRef, Pointer<_CFRef>)
      >('SecItemCopyMatching');
  static final _update = _security
      .lookupFunction<
        Int32 Function(_CFRef, _CFRef),
        int Function(_CFRef, _CFRef)
      >('SecItemUpdate');
  static final _delete = _security
      .lookupFunction<Int32 Function(_CFRef), int Function(_CFRef)>(
        'SecItemDelete',
      );

  static _CFRef _securityConstant(String name) =>
      _security.lookup<_CFRef>(name).value;

  static _CFRef _cfConstant(String name) => _cf.lookup<_CFRef>(name).value;

  static String? read(String service, String account) {
    return _withQuery(
      service,
      account,
      {
        _securityConstant('kSecReturnData'): _cfConstant('kCFBooleanTrue'),
        _securityConstant('kSecMatchLimit'): _securityConstant(
          'kSecMatchLimitOne',
        ),
      },
      (query) {
        return using((arena) {
          final out = arena<_CFRef>();
          final status = _copyMatching(query, out);
          if (status == _itemNotFound) {
            return null;
          }
          if (status != 0) {
            throw SecretStoreException('SecItemCopyMatching', status);
          }
          try {
            final length = _dataLength(out.value);
            return utf8.decode(_dataBytes(out.value).asTypedList(length));
          } finally {
            _release(out.value);
          }
        });
      },
    );
  }

  static void write(String service, String account, String secret) {
    final bytes = utf8.encode(secret);
    final data = using((arena) {
      final buffer = arena<Uint8>(bytes.length);
      buffer.asTypedList(bytes.length).setAll(0, bytes);
      final data = _createData(nullptr, buffer, bytes.length);
      buffer.asTypedList(bytes.length).fillRange(0, bytes.length, 0);
      return data;
    });
    try {
      final valueKey = _securityConstant('kSecValueData');
      final status = _withQuery(service, account, {
        valueKey: data,
      }, (attributes) => _add(attributes, nullptr));
      if (status == _duplicateItem) {
        final updated = _withQuery(
          service,
          account,
          const {},
          (query) => _withDictionary({valueKey: data}, (changes) {
            return _update(query, changes);
          }),
        );
        if (updated != 0) {
          throw SecretStoreException('SecItemUpdate', updated);
        }
      } else if (status != 0) {
        throw SecretStoreException('SecItemAdd', status);
      }
    } finally {
      _release(data);
    }
  }

  static void delete(String service, String account) {
    final status = _withQuery(service, account, const {}, _delete);
    if (status != 0 && status != _itemNotFound) {
      throw SecretStoreException('SecItemDelete', status);
    }
  }

  static T _withQuery<T>(
    String serviceName,
    String account,
    Map<_CFRef, _CFRef> extra,
    T Function(_CFRef query) use,
  ) {
    final service = _string(serviceName);
    final name = _string(account);
    try {
      return _withDictionary({
        _securityConstant('kSecClass'): _securityConstant(
          'kSecClassGenericPassword',
        ),
        _securityConstant('kSecAttrService'): service,
        _securityConstant('kSecAttrAccount'): name,
        ...extra,
      }, use);
    } finally {
      _release(service);
      _release(name);
    }
  }

  static T _withDictionary<T>(
    Map<_CFRef, _CFRef> entries,
    T Function(_CFRef dictionary) use,
  ) {
    final dictionary = using((arena) {
      final keys = arena<_CFRef>(entries.length);
      final values = arena<_CFRef>(entries.length);
      var index = 0;
      for (final MapEntry(:key, :value) in entries.entries) {
        keys[index] = key;
        values[index] = value;
        index++;
      }
      return _createDictionary(
        nullptr,
        keys,
        values,
        entries.length,
        _cf.lookup<Void>('kCFTypeDictionaryKeyCallBacks'),
        _cf.lookup<Void>('kCFTypeDictionaryValueCallBacks'),
      );
    });
    try {
      return use(dictionary);
    } finally {
      _release(dictionary);
    }
  }

  static _CFRef _string(String value) => using(
    (arena) => _createString(
      nullptr,
      value.toNativeUtf8(allocator: arena),
      _utf8Encoding,
    ),
  );
}

class LinuxLibsecretStore implements SecretStore {
  const LinuxLibsecretStore({this.service});

  final String? service;

  String get effectiveService => service ?? profileSecretStoreServiceName();

  static LinuxLibsecretStore? tryOpen({String? service}) {
    try {
      final libsecret = DynamicLibrary.open('libsecret-1.so.0');
      DynamicLibrary.open('libglib-2.0.so.0');
      libsecret.lookup<Void>('secret_password_storev_sync');
      return LinuxLibsecretStore(service: service);
    } on ArgumentError {
      return null;
    }
  }

  @override
  Future<String?> read(String account) {
    final targetService = effectiveService;
    return Isolate.run(() => _LinuxLibsecret.read(targetService, account));
  }

  @override
  Future<void> write(String account, String secret) {
    final targetService = effectiveService;
    return Isolate.run(
      () => _LinuxLibsecret.write(targetService, account, secret),
    );
  }

  @override
  Future<void> delete(String account) {
    final targetService = effectiveService;
    return Isolate.run(() => _LinuxLibsecret.delete(targetService, account));
  }
}

final class _GError extends Struct {
  @Uint32()
  external int domain;

  @Int32()
  external int code;

  external Pointer<Utf8> message;
}

abstract final class _LinuxLibsecret {
  static const _schemaName = 'com.follow.clash.Secret';
  static const _secretSchemaNone = 0;

  static T _withContext<T>(
    String service,
    String account,
    T Function(
      DynamicLibrary libsecret,
      Arena arena,
      Pointer<Void> schema,
      Pointer<Void> attributes,
      void Function(Pointer<_GError>) gErrorFree,
    )
    run,
  ) {
    final DynamicLibrary libsecret;
    final DynamicLibrary glib;
    final Pointer<Void> Function(Pointer<Void>, Pointer<Void>) gHashTableNew;
    final int Function(Pointer<Void>, Pointer<Void>, Pointer<Void>)
    gHashTableInsert;
    final void Function(Pointer<Void>) gHashTableUnref;
    final void Function(Pointer<_GError>) gErrorFree;
    final Pointer<Void> gStrHash;
    final Pointer<Void> gStrEqual;
    final Pointer<Void> Function(Pointer<Utf8>, int, Pointer<Void>)
    secretSchemaNewv;
    final void Function(Pointer<Void>) secretSchemaUnref;
    try {
      libsecret = DynamicLibrary.open('libsecret-1.so.0');
      glib = DynamicLibrary.open('libglib-2.0.so.0');
      gHashTableNew = glib
          .lookupFunction<
            Pointer<Void> Function(Pointer<Void>, Pointer<Void>),
            Pointer<Void> Function(Pointer<Void>, Pointer<Void>)
          >('g_hash_table_new');
      gHashTableInsert = glib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Void>, Pointer<Void>),
            int Function(Pointer<Void>, Pointer<Void>, Pointer<Void>)
          >('g_hash_table_insert');
      gHashTableUnref = glib
          .lookupFunction<
            Void Function(Pointer<Void>),
            void Function(Pointer<Void>)
          >('g_hash_table_unref');
      gErrorFree = glib
          .lookupFunction<
            Void Function(Pointer<_GError>),
            void Function(Pointer<_GError>)
          >('g_error_free');
      gStrHash = glib.lookup<Void>('g_str_hash');
      gStrEqual = glib.lookup<Void>('g_str_equal');
      secretSchemaNewv = libsecret
          .lookupFunction<
            Pointer<Void> Function(Pointer<Utf8>, Int32, Pointer<Void>),
            Pointer<Void> Function(Pointer<Utf8>, int, Pointer<Void>)
          >('secret_schema_newv');
      secretSchemaUnref = libsecret
          .lookupFunction<
            Void Function(Pointer<Void>),
            void Function(Pointer<Void>)
          >('secret_schema_unref');
    } on ArgumentError {
      throw const SecretStoreException('libsecret', -1);
    }

    return using((arena) {
      final serviceKey = 'service'.toNativeUtf8(allocator: arena);
      final accountKey = 'account'.toNativeUtf8(allocator: arena);
      final schemaAttrs = gHashTableNew(gStrHash, gStrEqual);
      late final Pointer<Void> schema;
      try {
        gHashTableInsert(schemaAttrs, serviceKey.cast(), nullptr);
        gHashTableInsert(schemaAttrs, accountKey.cast(), nullptr);
        schema = secretSchemaNewv(
          _schemaName.toNativeUtf8(allocator: arena),
          _secretSchemaNone,
          schemaAttrs,
        );
      } finally {
        gHashTableUnref(schemaAttrs);
      }
      if (schema == nullptr) {
        throw const SecretStoreException('secret_schema_newv', 0);
      }
      final attributes = gHashTableNew(gStrHash, gStrEqual);
      try {
        gHashTableInsert(
          attributes,
          serviceKey.cast(),
          service.toNativeUtf8(allocator: arena).cast(),
        );
        gHashTableInsert(
          attributes,
          accountKey.cast(),
          account.toNativeUtf8(allocator: arena).cast(),
        );
        return run(libsecret, arena, schema, attributes, gErrorFree);
      } finally {
        gHashTableUnref(attributes);
        secretSchemaUnref(schema);
      }
    });
  }

  static Never _throwGError(
    String operation,
    Pointer<_GError> error,
    void Function(Pointer<_GError>) gErrorFree,
  ) {
    final code = error.ref.code;
    gErrorFree(error);
    throw SecretStoreException(operation, code);
  }

  static String? read(String service, String account) {
    return _withContext(service, account, (
      libsecret,
      arena,
      schema,
      attributes,
      gErrorFree,
    ) {
      final lookup = libsecret
          .lookupFunction<
            Pointer<Utf8> Function(
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Pointer<_GError>>,
            ),
            Pointer<Utf8> Function(
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Pointer<_GError>>,
            )
          >('secret_password_lookupv_sync');
      final passwordFree = libsecret
          .lookupFunction<
            Void Function(Pointer<Utf8>),
            void Function(Pointer<Utf8>)
          >('secret_password_free');
      final errorOut = arena<Pointer<_GError>>()..value = nullptr;
      final raw = lookup(schema, attributes, nullptr, errorOut);
      if (errorOut.value != nullptr) {
        _throwGError(
          'secret_password_lookupv_sync',
          errorOut.value,
          gErrorFree,
        );
      }
      if (raw == nullptr) {
        return null;
      }
      try {
        return raw.toDartString();
      } finally {
        passwordFree(raw);
      }
    });
  }

  static void write(String service, String account, String secret) {
    _withContext(service, account, (
      libsecret,
      arena,
      schema,
      attributes,
      gErrorFree,
    ) {
      final store = libsecret
          .lookupFunction<
            Int32 Function(
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Utf8>,
              Pointer<Utf8>,
              Pointer<Utf8>,
              Pointer<Void>,
              Pointer<Pointer<_GError>>,
            ),
            int Function(
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Utf8>,
              Pointer<Utf8>,
              Pointer<Utf8>,
              Pointer<Void>,
              Pointer<Pointer<_GError>>,
            )
          >('secret_password_storev_sync');
      final errorOut = arena<Pointer<_GError>>()..value = nullptr;
      final passwordBytes = utf8.encode(secret);
      final passwordPtr = secret.toNativeUtf8(allocator: arena);
      final ok = store(
        schema,
        attributes,
        'default'.toNativeUtf8(allocator: arena),
        '$service: $account'.toNativeUtf8(allocator: arena),
        passwordPtr,
        nullptr,
        errorOut,
      );
      if (passwordBytes.isNotEmpty) {
        passwordPtr
            .cast<Uint8>()
            .asTypedList(passwordBytes.length)
            .fillRange(0, passwordBytes.length, 0);
      }
      if (errorOut.value != nullptr) {
        _throwGError('secret_password_storev_sync', errorOut.value, gErrorFree);
      }
      if (ok == 0) {
        throw const SecretStoreException('secret_password_storev_sync', 0);
      }
    });
  }

  static void delete(String service, String account) {
    _withContext(service, account, (
      libsecret,
      arena,
      schema,
      attributes,
      gErrorFree,
    ) {
      final clear = libsecret
          .lookupFunction<
            Int32 Function(
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Pointer<_GError>>,
            ),
            int Function(
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Void>,
              Pointer<Pointer<_GError>>,
            )
          >('secret_password_clearv_sync');
      final errorOut = arena<Pointer<_GError>>()..value = nullptr;
      clear(schema, attributes, nullptr, errorOut);
      if (errorOut.value != nullptr) {
        _throwGError('secret_password_clearv_sync', errorOut.value, gErrorFree);
      }
    });
  }
}
