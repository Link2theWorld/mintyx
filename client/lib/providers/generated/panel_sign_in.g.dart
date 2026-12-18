// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../panel_sign_in.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(panelSignIn)
final panelSignInProvider = PanelSignInFamily._();

final class PanelSignInProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelSignInState>,
          PanelSignInState,
          FutureOr<PanelSignInState>
        >
    with $FutureModifier<PanelSignInState>, $FutureProvider<PanelSignInState> {
  PanelSignInProvider._({
    required PanelSignInFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'panelSignInProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelSignInHash();

  @override
  String toString() {
    return r'panelSignInProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PanelSignInState> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelSignInState> create(Ref ref) {
    final argument = this.argument as String;
    return panelSignIn(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelSignInProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelSignInHash() => r'73f6564f330a289b917f4f15ef854c13816fce7d';

final class PanelSignInFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelSignInState>, String> {
  PanelSignInFamily._()
    : super(
        retry: null,
        name: r'panelSignInProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  PanelSignInProvider call(String id) =>
      PanelSignInProvider._(argument: id, from: this);

  @override
  String toString() => r'panelSignInProvider';
}

@ProviderFor(loginHardwareAvailable)
final loginHardwareAvailableProvider = LoginHardwareAvailableProvider._();

final class LoginHardwareAvailableProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  LoginHardwareAvailableProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'loginHardwareAvailableProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$loginHardwareAvailableHash();

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    return loginHardwareAvailable(ref);
  }
}

String _$loginHardwareAvailableHash() =>
    r'4f836d915f537c61a6ccbdc74214f18fa5ed8d95';

@ProviderFor(PanelSignInActions)
final panelSignInActionsProvider = PanelSignInActionsProvider._();

final class PanelSignInActionsProvider
    extends $NotifierProvider<PanelSignInActions, void> {
  PanelSignInActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'panelSignInActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$panelSignInActionsHash();

  @$internal
  @override
  PanelSignInActions create() => PanelSignInActions();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$panelSignInActionsHash() =>
    r'92c6ab9de0c52ead9903c18f42b17c77b7aba622';

abstract class _$PanelSignInActions extends $Notifier<void> {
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
