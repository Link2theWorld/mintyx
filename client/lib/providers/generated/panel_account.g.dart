// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../panel_account.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The panel admin signed in from this device. The session lives in memory
/// only and signs out once nothing watches it, as when its page closes.

@ProviderFor(PanelAccount)
final panelAccountProvider = PanelAccountFamily._();

/// The panel admin signed in from this device. The session lives in memory
/// only and signs out once nothing watches it, as when its page closes.
final class PanelAccountProvider
    extends $NotifierProvider<PanelAccount, PanelAccountState> {
  /// The panel admin signed in from this device. The session lives in memory
  /// only and signs out once nothing watches it, as when its page closes.
  PanelAccountProvider._({
    required PanelAccountFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'panelAccountProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelAccountHash();

  @override
  String toString() {
    return r'panelAccountProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  PanelAccount create() => PanelAccount();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PanelAccountState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PanelAccountState>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PanelAccountProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelAccountHash() => r'2b60dc0b4310a510a98575aaad4714fd8e95b37f';

/// The panel admin signed in from this device. The session lives in memory
/// only and signs out once nothing watches it, as when its page closes.

final class PanelAccountFamily extends $Family
    with
        $ClassFamilyOverride<
          PanelAccount,
          PanelAccountState,
          PanelAccountState,
          PanelAccountState,
          String
        > {
  PanelAccountFamily._()
    : super(
        retry: null,
        name: r'panelAccountProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The panel admin signed in from this device. The session lives in memory
  /// only and signs out once nothing watches it, as when its page closes.

  PanelAccountProvider call(String id) =>
      PanelAccountProvider._(argument: id, from: this);

  @override
  String toString() => r'panelAccountProvider';
}

/// The panel admin signed in from this device. The session lives in memory
/// only and signs out once nothing watches it, as when its page closes.

abstract class _$PanelAccount extends $Notifier<PanelAccountState> {
  late final _$args = ref.$arg as String;
  String get id => _$args;

  PanelAccountState build(String id);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<PanelAccountState, PanelAccountState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PanelAccountState, PanelAccountState>,
              PanelAccountState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}

/// The account's data reads the session without depending on it, so that
/// the account can reload it after a change.

@ProviderFor(panelTotpEnabled)
final panelTotpEnabledProvider = PanelTotpEnabledFamily._();

/// The account's data reads the session without depending on it, so that
/// the account can reload it after a change.

final class PanelTotpEnabledProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  /// The account's data reads the session without depending on it, so that
  /// the account can reload it after a change.
  PanelTotpEnabledProvider._({
    required PanelTotpEnabledFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelTotpEnabledProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelTotpEnabledHash();

  @override
  String toString() {
    return r'panelTotpEnabledProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    final argument = this.argument as String;
    return panelTotpEnabled(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelTotpEnabledProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelTotpEnabledHash() => r'eff7ebd199068dafc0590e13f093b796b058dca4';

/// The account's data reads the session without depending on it, so that
/// the account can reload it after a change.

final class PanelTotpEnabledFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<bool>, String> {
  PanelTotpEnabledFamily._()
    : super(
        retry: _noRetry,
        name: r'panelTotpEnabledProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The account's data reads the session without depending on it, so that
  /// the account can reload it after a change.

  PanelTotpEnabledProvider call(String id) =>
      PanelTotpEnabledProvider._(argument: id, from: this);

  @override
  String toString() => r'panelTotpEnabledProvider';
}

@ProviderFor(panelTokens)
final panelTokensProvider = PanelTokensFamily._();

final class PanelTokensProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<PanelToken>>,
          List<PanelToken>,
          FutureOr<List<PanelToken>>
        >
    with $FutureModifier<List<PanelToken>>, $FutureProvider<List<PanelToken>> {
  PanelTokensProvider._({
    required PanelTokensFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelTokensProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelTokensHash();

  @override
  String toString() {
    return r'panelTokensProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<PanelToken>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<PanelToken>> create(Ref ref) {
    final argument = this.argument as String;
    return panelTokens(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelTokensProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelTokensHash() => r'8d0b0b3b92d5d332db4f6c1f73cb3ab687703ad1';

final class PanelTokensFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<PanelToken>>, String> {
  PanelTokensFamily._()
    : super(
        retry: _noRetry,
        name: r'panelTokensProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelTokensProvider call(String id) =>
      PanelTokensProvider._(argument: id, from: this);

  @override
  String toString() => r'panelTokensProvider';
}

@ProviderFor(panelLoginKeys)
final panelLoginKeysProvider = PanelLoginKeysFamily._();

final class PanelLoginKeysProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<PanelLoginKey>>,
          List<PanelLoginKey>,
          FutureOr<List<PanelLoginKey>>
        >
    with
        $FutureModifier<List<PanelLoginKey>>,
        $FutureProvider<List<PanelLoginKey>> {
  PanelLoginKeysProvider._({
    required PanelLoginKeysFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelLoginKeysProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelLoginKeysHash();

  @override
  String toString() {
    return r'panelLoginKeysProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<PanelLoginKey>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<PanelLoginKey>> create(Ref ref) {
    final argument = this.argument as String;
    return panelLoginKeys(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelLoginKeysProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelLoginKeysHash() => r'50854124dacb1dfef040942fd5d96a94ff6c8df9';

final class PanelLoginKeysFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<PanelLoginKey>>, String> {
  PanelLoginKeysFamily._()
    : super(
        retry: _noRetry,
        name: r'panelLoginKeysProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelLoginKeysProvider call(String id) =>
      PanelLoginKeysProvider._(argument: id, from: this);

  @override
  String toString() => r'panelLoginKeysProvider';
}
