// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../exit_hops.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The paired server at [host], or null where none is.

@ProviderFor(panelServerAt)
final panelServerAtProvider = PanelServerAtFamily._();

/// The paired server at [host], or null where none is.

final class PanelServerAtProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// The paired server at [host], or null where none is.
  PanelServerAtProvider._({
    required PanelServerAtFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'panelServerAtProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelServerAtHash();

  @override
  String toString() {
    return r'panelServerAtProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    final argument = this.argument as String;
    return panelServerAt(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PanelServerAtProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelServerAtHash() => r'e72869d3d586dae764587fc756bc47aad71606de';

/// The paired server at [host], or null where none is.

final class PanelServerAtFamily extends $Family
    with $FunctionalFamilyOverride<String?, String> {
  PanelServerAtFamily._()
    : super(
        retry: null,
        name: r'panelServerAtProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The paired server at [host], or null where none is.

  PanelServerAtProvider call(String host) =>
      PanelServerAtProvider._(argument: host, from: this);

  @override
  String toString() => r'panelServerAtProvider';
}

/// The exits the line [node] connects to hands its traffic on through, nearest
/// first, as the panel of [serverId] has them; empty where it has no such line.

@ProviderFor(exitHops)
final exitHopsProvider = ExitHopsFamily._();

/// The exits the line [node] connects to hands its traffic on through, nearest
/// first, as the panel of [serverId] has them; empty where it has no such line.

final class ExitHopsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<PanelExit>>,
          List<PanelExit>,
          FutureOr<List<PanelExit>>
        >
    with $FutureModifier<List<PanelExit>>, $FutureProvider<List<PanelExit>> {
  /// The exits the line [node] connects to hands its traffic on through, nearest
  /// first, as the panel of [serverId] has them; empty where it has no such line.
  ExitHopsProvider._({
    required ExitHopsFamily super.from,
    required (String, Proxy) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'exitHopsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$exitHopsHash();

  @override
  String toString() {
    return r'exitHopsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<PanelExit>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<PanelExit>> create(Ref ref) {
    final argument = this.argument as (String, Proxy);
    return exitHops(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is ExitHopsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$exitHopsHash() => r'5cbcdb3fe428850cafd169b1e5fa73452a5c7dcd';

/// The exits the line [node] connects to hands its traffic on through, nearest
/// first, as the panel of [serverId] has them; empty where it has no such line.

final class ExitHopsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<PanelExit>>, (String, Proxy)> {
  ExitHopsFamily._()
    : super(
        retry: _noRetry,
        name: r'exitHopsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The exits the line [node] connects to hands its traffic on through, nearest
  /// first, as the panel of [serverId] has them; empty where it has no such line.

  ExitHopsProvider call(String serverId, Proxy node) =>
      ExitHopsProvider._(argument: (serverId, node), from: this);

  @override
  String toString() => r'exitHopsProvider';
}
