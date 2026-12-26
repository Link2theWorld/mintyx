// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../usage.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Keeps what the Core counts, while the setting is on. Its value counts the
/// times something was stored, for what reads the store to follow.

@ProviderFor(UsageRecorder)
final usageRecorderProvider = UsageRecorderProvider._();

/// Keeps what the Core counts, while the setting is on. Its value counts the
/// times something was stored, for what reads the store to follow.
final class UsageRecorderProvider
    extends $NotifierProvider<UsageRecorder, int> {
  /// Keeps what the Core counts, while the setting is on. Its value counts the
  /// times something was stored, for what reads the store to follow.
  UsageRecorderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'usageRecorderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$usageRecorderHash();

  @$internal
  @override
  UsageRecorder create() => UsageRecorder();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$usageRecorderHash() => r'c9e8ecc6945612b9a102de3adeb65323122f1f8c';

/// Keeps what the Core counts, while the setting is on. Its value counts the
/// times something was stored, for what reads the store to follow.

abstract class _$UsageRecorder extends $Notifier<int> {
  int build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<int, int>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<int, int>,
              int,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// All a page shows of [range], read together so that its parts agree.

@ProviderFor(usageReport)
final usageReportProvider = UsageReportFamily._();

/// All a page shows of [range], read together so that its parts agree.

final class UsageReportProvider
    extends
        $FunctionalProvider<
          AsyncValue<UsageReport>,
          UsageReport,
          FutureOr<UsageReport>
        >
    with $FutureModifier<UsageReport>, $FutureProvider<UsageReport> {
  /// All a page shows of [range], read together so that its parts agree.
  UsageReportProvider._({
    required UsageReportFamily super.from,
    required (UsageRange, int?, UsageFilter, String) super.argument,
  }) : super(
         retry: null,
         name: r'usageReportProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$usageReportHash();

  @override
  String toString() {
    return r'usageReportProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<UsageReport> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<UsageReport> create(Ref ref) {
    final argument = this.argument as (UsageRange, int?, UsageFilter, String);
    return usageReport(ref, argument.$1, argument.$2, argument.$3, argument.$4);
  }

  @override
  bool operator ==(Object other) {
    return other is UsageReportProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$usageReportHash() => r'50dd7ba2a9ac44f42515423396f5af09ee9462e5';

/// All a page shows of [range], read together so that its parts agree.

final class UsageReportFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<UsageReport>,
          (UsageRange, int?, UsageFilter, String)
        > {
  UsageReportFamily._()
    : super(
        retry: null,
        name: r'usageReportProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// All a page shows of [range], read together so that its parts agree.

  UsageReportProvider call(
    UsageRange range,
    int? bar,
    UsageFilter filter,
    String search,
  ) =>
      UsageReportProvider._(argument: (range, bar, filter, search), from: this);

  @override
  String toString() => r'usageReportProvider';
}

/// What the requests page is narrowed to, also from the usage page.

@ProviderFor(RequestsFilter)
final requestsFilterProvider = RequestsFilterProvider._();

/// What the requests page is narrowed to, also from the usage page.
final class RequestsFilterProvider
    extends $NotifierProvider<RequestsFilter, UsageFilter> {
  /// What the requests page is narrowed to, also from the usage page.
  RequestsFilterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'requestsFilterProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$requestsFilterHash();

  @$internal
  @override
  RequestsFilter create() => RequestsFilter();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UsageFilter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UsageFilter>(value),
    );
  }
}

String _$requestsFilterHash() => r'c04b3082b5fbcdd6733afcd2976ed8257fe852c3';

/// What the requests page is narrowed to, also from the usage page.

abstract class _$RequestsFilter extends $Notifier<UsageFilter> {
  UsageFilter build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<UsageFilter, UsageFilter>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<UsageFilter, UsageFilter>,
              UsageFilter,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
