// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../panel_backup.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(panelPairingsKdf)
final panelPairingsKdfProvider = PanelPairingsKdfProvider._();

final class PanelPairingsKdfProvider
    extends
        $FunctionalProvider<
          PanelPairingsKdf,
          PanelPairingsKdf,
          PanelPairingsKdf
        >
    with $Provider<PanelPairingsKdf> {
  PanelPairingsKdfProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'panelPairingsKdfProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$panelPairingsKdfHash();

  @$internal
  @override
  $ProviderElement<PanelPairingsKdf> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PanelPairingsKdf create(Ref ref) {
    return panelPairingsKdf(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PanelPairingsKdf value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PanelPairingsKdf>(value),
    );
  }
}

String _$panelPairingsKdfHash() => r'5940c88aabbf9f62d396c3cfde1fe738a5aaad21';

/// Panel checks go through the core's mixed port while it runs, and a restored
/// port takes effect only after `SetupAction.updateConfigDebounce`.

@ProviderFor(panelRestoreRetryDelay)
final panelRestoreRetryDelayProvider = PanelRestoreRetryDelayProvider._();

/// Panel checks go through the core's mixed port while it runs, and a restored
/// port takes effect only after `SetupAction.updateConfigDebounce`.

final class PanelRestoreRetryDelayProvider
    extends $FunctionalProvider<Duration, Duration, Duration>
    with $Provider<Duration> {
  /// Panel checks go through the core's mixed port while it runs, and a restored
  /// port takes effect only after `SetupAction.updateConfigDebounce`.
  PanelRestoreRetryDelayProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'panelRestoreRetryDelayProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$panelRestoreRetryDelayHash();

  @$internal
  @override
  $ProviderElement<Duration> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Duration create(Ref ref) {
    return panelRestoreRetryDelay(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Duration value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Duration>(value),
    );
  }
}

String _$panelRestoreRetryDelayHash() =>
    r'a0082bc2cc092e59447d0bb5e31b4e9fa8bf3478';

/// Backs up and restores paired servers. A restore changes no server here, and
/// sets a server's secret only where the stored one is gone or turned away.

@ProviderFor(PanelBackup)
final panelBackupProvider = PanelBackupProvider._();

/// Backs up and restores paired servers. A restore changes no server here, and
/// sets a server's secret only where the stored one is gone or turned away.
final class PanelBackupProvider extends $NotifierProvider<PanelBackup, void> {
  /// Backs up and restores paired servers. A restore changes no server here, and
  /// sets a server's secret only where the stored one is gone or turned away.
  PanelBackupProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'panelBackupProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$panelBackupHash();

  @$internal
  @override
  PanelBackup create() => PanelBackup();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$panelBackupHash() => r'5435a5a849f0564a98d7463727e985a114752663';

/// Backs up and restores paired servers. A restore changes no server here, and
/// sets a server's secret only where the stored one is gone or turned away.

abstract class _$PanelBackup extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
