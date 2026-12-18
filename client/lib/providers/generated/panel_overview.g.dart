// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../panel_overview.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Null from a panel too old to report on its host.

@ProviderFor(panelHostHealth)
final panelHostHealthProvider = PanelHostHealthFamily._();

/// Null from a panel too old to report on its host.

final class PanelHostHealthProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelHostHealth?>,
          PanelHostHealth?,
          FutureOr<PanelHostHealth?>
        >
    with $FutureModifier<PanelHostHealth?>, $FutureProvider<PanelHostHealth?> {
  /// Null from a panel too old to report on its host.
  PanelHostHealthProvider._({
    required PanelHostHealthFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelHostHealthProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelHostHealthHash();

  @override
  String toString() {
    return r'panelHostHealthProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PanelHostHealth?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelHostHealth?> create(Ref ref) {
    final argument = this.argument as String;
    return panelHostHealth(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelHostHealthProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelHostHealthHash() => r'74bef788a974d05c883b1b11562c54ed9ab722a1';

/// Null from a panel too old to report on its host.

final class PanelHostHealthFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelHostHealth?>, String> {
  PanelHostHealthFamily._()
    : super(
        retry: _noRetry,
        name: r'panelHostHealthProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Null from a panel too old to report on its host.

  PanelHostHealthProvider call(String id) =>
      PanelHostHealthProvider._(argument: id, from: this);

  @override
  String toString() => r'panelHostHealthProvider';
}

/// Waits for every answer, or a failure, keeping the last report meanwhile.

@ProviderFor(PanelServerCheck)
final panelServerCheckProvider = PanelServerCheckFamily._();

/// Waits for every answer, or a failure, keeping the last report meanwhile.
final class PanelServerCheckProvider
    extends $NotifierProvider<PanelServerCheck, PanelServerReport?> {
  /// Waits for every answer, or a failure, keeping the last report meanwhile.
  PanelServerCheckProvider._({
    required PanelServerCheckFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'panelServerCheckProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelServerCheckHash();

  @override
  String toString() {
    return r'panelServerCheckProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  PanelServerCheck create() => PanelServerCheck();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PanelServerReport? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PanelServerReport?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PanelServerCheckProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelServerCheckHash() => r'763bf2245b7ab2aee97e32ef6b62d327310ce33a';

/// Waits for every answer, or a failure, keeping the last report meanwhile.

final class PanelServerCheckFamily extends $Family
    with
        $ClassFamilyOverride<
          PanelServerCheck,
          PanelServerReport?,
          PanelServerReport?,
          PanelServerReport?,
          String
        > {
  PanelServerCheckFamily._()
    : super(
        retry: null,
        name: r'panelServerCheckProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Waits for every answer, or a failure, keeping the last report meanwhile.

  PanelServerCheckProvider call(String id) =>
      PanelServerCheckProvider._(argument: id, from: this);

  @override
  String toString() => r'panelServerCheckProvider';
}

/// Waits for every answer, or a failure, keeping the last report meanwhile.

abstract class _$PanelServerCheck extends $Notifier<PanelServerReport?> {
  late final _$args = ref.$arg as String;
  String get id => _$args;

  PanelServerReport? build(String id);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<PanelServerReport?, PanelServerReport?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PanelServerReport?, PanelServerReport?>,
              PanelServerReport?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}

@ProviderFor(panelServersSummary)
final panelServersSummaryProvider = PanelServersSummaryProvider._();

final class PanelServersSummaryProvider
    extends
        $FunctionalProvider<
          ({int attention, int ok}),
          ({int attention, int ok}),
          ({int attention, int ok})
        >
    with $Provider<({int attention, int ok})> {
  PanelServersSummaryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'panelServersSummaryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$panelServersSummaryHash();

  @$internal
  @override
  $ProviderElement<({int attention, int ok})> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ({int attention, int ok}) create(Ref ref) {
    return panelServersSummary(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(({int attention, int ok}) value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<({int attention, int ok})>(value),
    );
  }
}

String _$panelServersSummaryHash() =>
    r'd48853b6c83dd79d471fc6b5ca245d72e7eae0f2';
