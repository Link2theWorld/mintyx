// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../ai_activity.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(aiLimits)
final aiLimitsProvider = AiLimitsProvider._();

final class AiLimitsProvider
    extends $FunctionalProvider<AiLimits, AiLimits, AiLimits>
    with $Provider<AiLimits> {
  AiLimitsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'aiLimitsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$aiLimitsHash();

  @$internal
  @override
  $ProviderElement<AiLimits> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AiLimits create(Ref ref) {
    return aiLimits(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AiLimits value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AiLimits>(value),
    );
  }
}

String _$aiLimitsHash() => r'44b6fb73e1c85471b5b892333d284976cd79fa57';

/// Null where no coding agent runs beside the app.

@ProviderFor(aiMachineReader)
final aiMachineReaderProvider = AiMachineReaderProvider._();

/// Null where no coding agent runs beside the app.

final class AiMachineReaderProvider
    extends
        $FunctionalProvider<
          Future<AiMachine> Function()?,
          Future<AiMachine> Function()?,
          Future<AiMachine> Function()?
        >
    with $Provider<Future<AiMachine> Function()?> {
  /// Null where no coding agent runs beside the app.
  AiMachineReaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'aiMachineReaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$aiMachineReaderHash();

  @$internal
  @override
  $ProviderElement<Future<AiMachine> Function()?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Future<AiMachine> Function()? create(Ref ref) {
    return aiMachineReader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Future<AiMachine> Function()? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Future<AiMachine> Function()?>(
        value,
      ),
    );
  }
}

String _$aiMachineReaderHash() => r'332e6f01fb5d70218f5da989d340df4e0a1b9085';

@ProviderFor(userIdleReader)
final userIdleReaderProvider = UserIdleReaderProvider._();

final class UserIdleReaderProvider
    extends
        $FunctionalProvider<
          Duration? Function(),
          Duration? Function(),
          Duration? Function()
        >
    with $Provider<Duration? Function()> {
  UserIdleReaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'userIdleReaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$userIdleReaderHash();

  @$internal
  @override
  $ProviderElement<Duration? Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Duration? Function() create(Ref ref) {
    return userIdleReader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Duration? Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Duration? Function()>(value),
    );
  }
}

String _$userIdleReaderHash() => r'5b7179ca1462fae9d5fdbd81fa4f5edbd73bb6b3';

@ProviderFor(sessionActivityReader)
final sessionActivityReaderProvider = SessionActivityReaderProvider._();

final class SessionActivityReaderProvider
    extends
        $FunctionalProvider<
          Future<SessionActivity> Function()?,
          Future<SessionActivity> Function()?,
          Future<SessionActivity> Function()?
        >
    with $Provider<Future<SessionActivity> Function()?> {
  SessionActivityReaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionActivityReaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionActivityReaderHash();

  @$internal
  @override
  $ProviderElement<Future<SessionActivity> Function()?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Future<SessionActivity> Function()? create(Ref ref) {
    return sessionActivityReader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Future<SessionActivity> Function()? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Future<SessionActivity> Function()?>(
        value,
      ),
    );
  }
}

String _$sessionActivityReaderHash() =>
    r'2f6463e004ec7a4c8e3fc4a525c30fc32b4137c6';

/// Watches from the start of the app on, since the work it warns of is the
/// kind nobody is looking at.

@ProviderFor(AiActivityState)
final aiActivityStateProvider = AiActivityStateProvider._();

/// Watches from the start of the app on, since the work it warns of is the
/// kind nobody is looking at.
final class AiActivityStateProvider
    extends $NotifierProvider<AiActivityState, AiActivity> {
  /// Watches from the start of the app on, since the work it warns of is the
  /// kind nobody is looking at.
  AiActivityStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'aiActivityStateProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$aiActivityStateHash();

  @$internal
  @override
  AiActivityState create() => AiActivityState();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AiActivity value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AiActivity>(value),
    );
  }
}

String _$aiActivityStateHash() => r'01d88c91ca4afe0d961ce95e8f965dc50d5d544e';

/// Watches from the start of the app on, since the work it warns of is the
/// kind nobody is looking at.

abstract class _$AiActivityState extends $Notifier<AiActivity> {
  AiActivity build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AiActivity, AiActivity>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AiActivity, AiActivity>,
              AiActivity,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
