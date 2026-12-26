// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../panel_desk.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(panelDocker)
final panelDockerProvider = PanelDockerFamily._();

final class PanelDockerProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelDocker>,
          PanelDocker,
          FutureOr<PanelDocker>
        >
    with $FutureModifier<PanelDocker>, $FutureProvider<PanelDocker> {
  PanelDockerProvider._({
    required PanelDockerFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelDockerProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelDockerHash();

  @override
  String toString() {
    return r'panelDockerProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PanelDocker> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelDocker> create(Ref ref) {
    final argument = this.argument as String;
    return panelDocker(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelDockerProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelDockerHash() => r'ca97c563f31ebd7ee779bcb6e9316bfa0deb3591';

final class PanelDockerFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelDocker>, String> {
  PanelDockerFamily._()
    : super(
        retry: _noRetry,
        name: r'panelDockerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelDockerProvider call(String id) =>
      PanelDockerProvider._(argument: id, from: this);

  @override
  String toString() => r'panelDockerProvider';
}

@ProviderFor(panelDockerStats)
final panelDockerStatsProvider = PanelDockerStatsFamily._();

final class PanelDockerStatsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<PanelDockerStats>>,
          List<PanelDockerStats>,
          FutureOr<List<PanelDockerStats>>
        >
    with
        $FutureModifier<List<PanelDockerStats>>,
        $FutureProvider<List<PanelDockerStats>> {
  PanelDockerStatsProvider._({
    required PanelDockerStatsFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelDockerStatsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelDockerStatsHash();

  @override
  String toString() {
    return r'panelDockerStatsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<PanelDockerStats>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<PanelDockerStats>> create(Ref ref) {
    final argument = this.argument as String;
    return panelDockerStats(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelDockerStatsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelDockerStatsHash() => r'17d394cdf6682910af95c3af8943fa4db3d923c6';

final class PanelDockerStatsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<PanelDockerStats>>, String> {
  PanelDockerStatsFamily._()
    : super(
        retry: _noRetry,
        name: r'panelDockerStatsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelDockerStatsProvider call(String id) =>
      PanelDockerStatsProvider._(argument: id, from: this);

  @override
  String toString() => r'panelDockerStatsProvider';
}

@ProviderFor(panelDockerLog)
final panelDockerLogProvider = PanelDockerLogFamily._();

final class PanelDockerLogProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<String>>,
          List<String>,
          FutureOr<List<String>>
        >
    with $FutureModifier<List<String>>, $FutureProvider<List<String>> {
  PanelDockerLogProvider._({
    required PanelDockerLogFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelDockerLogProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelDockerLogHash();

  @override
  String toString() {
    return r'panelDockerLogProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<String>> create(Ref ref) {
    final argument = this.argument as (String, String);
    return panelDockerLog(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelDockerLogProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelDockerLogHash() => r'a2103efcacf085104cffe4bd7b1981498af93215';

final class PanelDockerLogFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<String>>, (String, String)> {
  PanelDockerLogFamily._()
    : super(
        retry: _noRetry,
        name: r'panelDockerLogProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelDockerLogProvider call(String id, String containerId) =>
      PanelDockerLogProvider._(argument: (id, containerId), from: this);

  @override
  String toString() => r'panelDockerLogProvider';
}

@ProviderFor(panelSites)
final panelSitesProvider = PanelSitesFamily._();

final class PanelSitesProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelSites>,
          PanelSites,
          FutureOr<PanelSites>
        >
    with $FutureModifier<PanelSites>, $FutureProvider<PanelSites> {
  PanelSitesProvider._({
    required PanelSitesFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelSitesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelSitesHash();

  @override
  String toString() {
    return r'panelSitesProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<PanelSites> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<PanelSites> create(Ref ref) {
    final argument = this.argument as (String, String);
    return panelSites(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelSitesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelSitesHash() => r'e08a1f8fcad70e5221cdcf11442a4cd357ba78dd';

final class PanelSitesFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelSites>, (String, String)> {
  PanelSitesFamily._()
    : super(
        retry: _noRetry,
        name: r'panelSitesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelSitesProvider call(String id, String server) =>
      PanelSitesProvider._(argument: (id, server), from: this);

  @override
  String toString() => r'panelSitesProvider';
}

@ProviderFor(panelSiteLog)
final panelSiteLogProvider = PanelSiteLogFamily._();

final class PanelSiteLogProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<String>>,
          List<String>,
          FutureOr<List<String>>
        >
    with $FutureModifier<List<String>>, $FutureProvider<List<String>> {
  PanelSiteLogProvider._({
    required PanelSiteLogFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelSiteLogProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelSiteLogHash();

  @override
  String toString() {
    return r'panelSiteLogProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<String>> create(Ref ref) {
    final argument = this.argument as (String, String);
    return panelSiteLog(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelSiteLogProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelSiteLogHash() => r'b835e9776d4de426106295d81233766085617c02';

final class PanelSiteLogFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<String>>, (String, String)> {
  PanelSiteLogFamily._()
    : super(
        retry: _noRetry,
        name: r'panelSiteLogProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelSiteLogProvider call(String id, String server) =>
      PanelSiteLogProvider._(argument: (id, server), from: this);

  @override
  String toString() => r'panelSiteLogProvider';
}

@ProviderFor(panelFolder)
final panelFolderProvider = PanelFolderFamily._();

final class PanelFolderProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelFolder>,
          PanelFolder,
          FutureOr<PanelFolder>
        >
    with $FutureModifier<PanelFolder>, $FutureProvider<PanelFolder> {
  PanelFolderProvider._({
    required PanelFolderFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelFolderProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelFolderHash();

  @override
  String toString() {
    return r'panelFolderProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<PanelFolder> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelFolder> create(Ref ref) {
    final argument = this.argument as (String, String);
    return panelFolder(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelFolderProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelFolderHash() => r'b3d1b5b73f5f6ee89e14d1ce51fd7d7b65bfea92';

final class PanelFolderFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelFolder>, (String, String)> {
  PanelFolderFamily._()
    : super(
        retry: _noRetry,
        name: r'panelFolderProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelFolderProvider call(String id, String path) =>
      PanelFolderProvider._(argument: (id, path), from: this);

  @override
  String toString() => r'panelFolderProvider';
}

@ProviderFor(panelTextFile)
final panelTextFileProvider = PanelTextFileFamily._();

final class PanelTextFileProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelTextFile>,
          PanelTextFile,
          FutureOr<PanelTextFile>
        >
    with $FutureModifier<PanelTextFile>, $FutureProvider<PanelTextFile> {
  PanelTextFileProvider._({
    required PanelTextFileFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelTextFileProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelTextFileHash();

  @override
  String toString() {
    return r'panelTextFileProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<PanelTextFile> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelTextFile> create(Ref ref) {
    final argument = this.argument as (String, String);
    return panelTextFile(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelTextFileProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelTextFileHash() => r'51f33f50a13179ef0e3e6920d8a280d21a2e20ce';

final class PanelTextFileFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelTextFile>, (String, String)> {
  PanelTextFileFamily._()
    : super(
        retry: _noRetry,
        name: r'panelTextFileProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelTextFileProvider call(String id, String path) =>
      PanelTextFileProvider._(argument: (id, path), from: this);

  @override
  String toString() => r'panelTextFileProvider';
}

@ProviderFor(panelFail2ban)
final panelFail2banProvider = PanelFail2banFamily._();

final class PanelFail2banProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelFail2ban>,
          PanelFail2ban,
          FutureOr<PanelFail2ban>
        >
    with $FutureModifier<PanelFail2ban>, $FutureProvider<PanelFail2ban> {
  PanelFail2banProvider._({
    required PanelFail2banFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelFail2banProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelFail2banHash();

  @override
  String toString() {
    return r'panelFail2banProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PanelFail2ban> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelFail2ban> create(Ref ref) {
    final argument = this.argument as String;
    return panelFail2ban(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelFail2banProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelFail2banHash() => r'30f7d811e3c5f039258b1ce6b58b1c773c80bbba';

final class PanelFail2banFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelFail2ban>, String> {
  PanelFail2banFamily._()
    : super(
        retry: _noRetry,
        name: r'panelFail2banProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelFail2banProvider call(String id) =>
      PanelFail2banProvider._(argument: id, from: this);

  @override
  String toString() => r'panelFail2banProvider';
}

@ProviderFor(panelVnstat)
final panelVnstatProvider = PanelVnstatFamily._();

final class PanelVnstatProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelVnstat>,
          PanelVnstat,
          FutureOr<PanelVnstat>
        >
    with $FutureModifier<PanelVnstat>, $FutureProvider<PanelVnstat> {
  PanelVnstatProvider._({
    required PanelVnstatFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelVnstatProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelVnstatHash();

  @override
  String toString() {
    return r'panelVnstatProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PanelVnstat> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelVnstat> create(Ref ref) {
    final argument = this.argument as String;
    return panelVnstat(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelVnstatProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelVnstatHash() => r'd08d19fe164727a2f9fa375e64d366875d8d998d';

final class PanelVnstatFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelVnstat>, String> {
  PanelVnstatFamily._()
    : super(
        retry: _noRetry,
        name: r'panelVnstatProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelVnstatProvider call(String id) =>
      PanelVnstatProvider._(argument: id, from: this);

  @override
  String toString() => r'panelVnstatProvider';
}

@ProviderFor(panelIperf3)
final panelIperf3Provider = PanelIperf3Family._();

final class PanelIperf3Provider
    extends
        $FunctionalProvider<
          AsyncValue<PanelIperf3>,
          PanelIperf3,
          FutureOr<PanelIperf3>
        >
    with $FutureModifier<PanelIperf3>, $FutureProvider<PanelIperf3> {
  PanelIperf3Provider._({
    required PanelIperf3Family super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelIperf3Provider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelIperf3Hash();

  @override
  String toString() {
    return r'panelIperf3Provider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PanelIperf3> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelIperf3> create(Ref ref) {
    final argument = this.argument as String;
    return panelIperf3(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelIperf3Provider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelIperf3Hash() => r'0a778eb77ad18cb883284fca5bcd0ea004a1b89c';

final class PanelIperf3Family extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelIperf3>, String> {
  PanelIperf3Family._()
    : super(
        retry: _noRetry,
        name: r'panelIperf3Provider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelIperf3Provider call(String id) =>
      PanelIperf3Provider._(argument: id, from: this);

  @override
  String toString() => r'panelIperf3Provider';
}

@ProviderFor(panelProcesses)
final panelProcessesProvider = PanelProcessesFamily._();

final class PanelProcessesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<PanelHostProcess>>,
          List<PanelHostProcess>,
          FutureOr<List<PanelHostProcess>>
        >
    with
        $FutureModifier<List<PanelHostProcess>>,
        $FutureProvider<List<PanelHostProcess>> {
  PanelProcessesProvider._({
    required PanelProcessesFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelProcessesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelProcessesHash();

  @override
  String toString() {
    return r'panelProcessesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<PanelHostProcess>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<PanelHostProcess>> create(Ref ref) {
    final argument = this.argument as String;
    return panelProcesses(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelProcessesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelProcessesHash() => r'8c24d80e82c01fa3f0a7773bfab41d814ae47f5a';

final class PanelProcessesFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<PanelHostProcess>>, String> {
  PanelProcessesFamily._()
    : super(
        retry: _noRetry,
        name: r'panelProcessesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelProcessesProvider call(String id) =>
      PanelProcessesProvider._(argument: id, from: this);

  @override
  String toString() => r'panelProcessesProvider';
}

@ProviderFor(panelHostNetwork)
final panelHostNetworkProvider = PanelHostNetworkFamily._();

final class PanelHostNetworkProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelHostNetwork>,
          PanelHostNetwork,
          FutureOr<PanelHostNetwork>
        >
    with $FutureModifier<PanelHostNetwork>, $FutureProvider<PanelHostNetwork> {
  PanelHostNetworkProvider._({
    required PanelHostNetworkFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelHostNetworkProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelHostNetworkHash();

  @override
  String toString() {
    return r'panelHostNetworkProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PanelHostNetwork> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelHostNetwork> create(Ref ref) {
    final argument = this.argument as String;
    return panelHostNetwork(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelHostNetworkProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelHostNetworkHash() => r'88e9e60da1584f39cd00802aea878eb5f2195ceb';

final class PanelHostNetworkFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelHostNetwork>, String> {
  PanelHostNetworkFamily._()
    : super(
        retry: _noRetry,
        name: r'panelHostNetworkProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelHostNetworkProvider call(String id) =>
      PanelHostNetworkProvider._(argument: id, from: this);

  @override
  String toString() => r'panelHostNetworkProvider';
}

@ProviderFor(panelCodingAgents)
final panelCodingAgentsProvider = PanelCodingAgentsFamily._();

final class PanelCodingAgentsProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelCodingAgents>,
          PanelCodingAgents,
          FutureOr<PanelCodingAgents>
        >
    with
        $FutureModifier<PanelCodingAgents>,
        $FutureProvider<PanelCodingAgents> {
  PanelCodingAgentsProvider._({
    required PanelCodingAgentsFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelCodingAgentsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelCodingAgentsHash();

  @override
  String toString() {
    return r'panelCodingAgentsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PanelCodingAgents> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelCodingAgents> create(Ref ref) {
    final argument = this.argument as String;
    return panelCodingAgents(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelCodingAgentsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelCodingAgentsHash() => r'1e779113c8eef187d9707b716274aa68a2881eb1';

final class PanelCodingAgentsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelCodingAgents>, String> {
  PanelCodingAgentsFamily._()
    : super(
        retry: _noRetry,
        name: r'panelCodingAgentsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelCodingAgentsProvider call(String id) =>
      PanelCodingAgentsProvider._(argument: id, from: this);

  @override
  String toString() => r'panelCodingAgentsProvider';
}

@ProviderFor(panelGraphLayout)
final panelGraphLayoutProvider = PanelGraphLayoutFamily._();

final class PanelGraphLayoutProvider
    extends
        $FunctionalProvider<
          AsyncValue<PanelGraphLayout>,
          PanelGraphLayout,
          FutureOr<PanelGraphLayout>
        >
    with $FutureModifier<PanelGraphLayout>, $FutureProvider<PanelGraphLayout> {
  PanelGraphLayoutProvider._({
    required PanelGraphLayoutFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'panelGraphLayoutProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$panelGraphLayoutHash();

  @override
  String toString() {
    return r'panelGraphLayoutProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PanelGraphLayout> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PanelGraphLayout> create(Ref ref) {
    final argument = this.argument as String;
    return panelGraphLayout(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is PanelGraphLayoutProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$panelGraphLayoutHash() => r'd8c459aca32ea0cfae48ab42ff550d74a74d60d9';

final class PanelGraphLayoutFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PanelGraphLayout>, String> {
  PanelGraphLayoutFamily._()
    : super(
        retry: _noRetry,
        name: r'panelGraphLayoutProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  PanelGraphLayoutProvider call(String id) =>
      PanelGraphLayoutProvider._(argument: id, from: this);

  @override
  String toString() => r'panelGraphLayoutProvider';
}

/// Every change the desktop's software windows make, each followed by a reload
/// of what it touched, whether the panel took it or not.

@ProviderFor(PanelDesk)
final panelDeskProvider = PanelDeskProvider._();

/// Every change the desktop's software windows make, each followed by a reload
/// of what it touched, whether the panel took it or not.
final class PanelDeskProvider extends $NotifierProvider<PanelDesk, void> {
  /// Every change the desktop's software windows make, each followed by a reload
  /// of what it touched, whether the panel took it or not.
  PanelDeskProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'panelDeskProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$panelDeskHash();

  @$internal
  @override
  PanelDesk create() => PanelDesk();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$panelDeskHash() => r'1a293d724c1a23beb2699ade669df63e5652fa27';

/// Every change the desktop's software windows make, each followed by a reload
/// of what it touched, whether the panel took it or not.

abstract class _$PanelDesk extends $Notifier<void> {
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
