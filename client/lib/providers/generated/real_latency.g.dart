// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../real_latency.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(realLatency)
final realLatencyProvider = RealLatencyProvider._();

final class RealLatencyProvider
    extends $FunctionalProvider<RealLatency, RealLatency, RealLatency>
    with $Provider<RealLatency> {
  RealLatencyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'realLatencyProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$realLatencyHash();

  @$internal
  @override
  $ProviderElement<RealLatency> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RealLatency create(Ref ref) {
    return realLatency(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RealLatency value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RealLatency>(value),
    );
  }
}

String _$realLatencyHash() => r'eb622991867f5b20ae8573ad9de96332fa7ea904';

@ProviderFor(RealLatencySwitch)
final realLatencySwitchProvider = RealLatencySwitchProvider._();

final class RealLatencySwitchProvider
    extends $NotifierProvider<RealLatencySwitch, RealLatencyTurn?> {
  RealLatencySwitchProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'realLatencySwitchProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$realLatencySwitchHash();

  @$internal
  @override
  RealLatencySwitch create() => RealLatencySwitch();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RealLatencyTurn? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RealLatencyTurn?>(value),
    );
  }
}

String _$realLatencySwitchHash() => r'7e4720983dfef91b6b0d19a79b7953a1ca576576';

abstract class _$RealLatencySwitch extends $Notifier<RealLatencyTurn?> {
  RealLatencyTurn? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<RealLatencyTurn?, RealLatencyTurn?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RealLatencyTurn?, RealLatencyTurn?>,
              RealLatencyTurn?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
