import 'dart:io';

import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:path/path.dart' show posix;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'generated/panel_desk.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

@Riverpod(retry: _noRetry)
Future<PanelDocker> panelDocker(Ref ref, String id) async =>
    (await ref.watch(panelApiProvider(id).future)).docker();

@Riverpod(retry: _noRetry)
Future<List<PanelDockerStats>> panelDockerStats(Ref ref, String id) async =>
    (await ref.watch(panelApiProvider(id).future)).dockerStats();

@Riverpod(retry: _noRetry)
Future<List<String>> panelDockerLog(
  Ref ref,
  String id,
  String containerId,
) async =>
    (await ref.watch(panelApiProvider(id).future)).dockerLog(containerId);

@Riverpod(retry: _noRetry)
Future<PanelSites> panelSites(Ref ref, String id, String server) async =>
    (await ref.watch(panelApiProvider(id).future)).sites(server);

@Riverpod(retry: _noRetry)
Future<List<String>> panelSiteLog(Ref ref, String id, String server) async =>
    (await ref.watch(panelApiProvider(id).future)).siteLog(server);

@Riverpod(retry: _noRetry)
Future<PanelFolder> panelFolder(Ref ref, String id, String path) async =>
    (await ref.watch(panelApiProvider(id).future)).folder(path);

@Riverpod(retry: _noRetry)
Future<PanelTextFile> panelTextFile(Ref ref, String id, String path) async =>
    (await ref.watch(panelApiProvider(id).future)).textFile(path);

@Riverpod(retry: _noRetry)
Future<PanelFail2ban> panelFail2ban(Ref ref, String id) async =>
    (await ref.watch(panelApiProvider(id).future)).fail2ban();

@Riverpod(retry: _noRetry)
Future<PanelVnstat> panelVnstat(Ref ref, String id) async =>
    (await ref.watch(panelApiProvider(id).future)).vnstat();

@Riverpod(retry: _noRetry)
Future<PanelIperf3> panelIperf3(Ref ref, String id) async {
  final iperf3 = await (await ref.watch(panelApiProvider(id).future)).iperf3();
  return iperf3.copyWith(listening: _reachable(ref, id, iperf3.listening));
}

/// The panel leaves the host empty until its public address is filled in.
PanelIperf3Listener? _reachable(
  Ref ref,
  String id,
  PanelIperf3Listener? listener,
) => listener == null || listener.host.isNotEmpty
    ? listener
    : listener.copyWith(host: ref.read(panelServerProvider(id))?.host ?? '');

@Riverpod(retry: _noRetry)
Future<List<PanelHostProcess>> panelProcesses(Ref ref, String id) async =>
    (await ref.watch(panelApiProvider(id).future)).processes();

@Riverpod(retry: _noRetry)
Future<PanelHostNetwork> panelHostNetwork(Ref ref, String id) async =>
    (await ref.watch(panelApiProvider(id).future)).hostNetwork();

@Riverpod(retry: _noRetry)
Future<PanelCodingAgents> panelCodingAgents(Ref ref, String id) async =>
    (await ref.watch(panelApiProvider(id).future)).codingAgents();

@Riverpod(retry: _noRetry)
Future<PanelGraphLayout> panelGraphLayout(Ref ref, String id) async =>
    (await ref.watch(panelApiProvider(id).future)).graphLayout();

/// Every change the desktop's software windows make, each followed by a reload
/// of what it touched, whether the panel took it or not.
@Riverpod(keepAlive: true)
class PanelDesk extends _$PanelDesk {
  final _transfers = <PanelTransferCancel, Future<void>>{};
  var _quitting = false;

  @override
  void build() {}

  Future<void> _transfer(
    PanelTransferCancel? cancel,
    Future<void> Function(PanelTransferCancel cancel) run,
  ) {
    final stop = cancel ?? PanelTransferCancel();
    if (_quitting) {
      stop.cancel();
      return Future.error(stop.cancelError!);
    }
    return _transfers[stop] = run(stop).whenComplete(() {
      _transfers.remove(stop);
    });
  }

  /// Calls off every transfer and starts no more, done once no half file is
  /// left: what ends with the app would stay on this device's disk. One that
  /// will not stop may not hold up the rest of a quit.
  Future<void> stopTransfers() async {
    _quitting = true;
    final running = _transfers.values.toList();
    for (final cancel in _transfers.keys.toList()) {
      cancel.cancel();
    }
    await Future.wait([
      for (final transfer in running) transfer.onError<Object>((_, _) {}),
    ]).timeout(const Duration(seconds: 1), onTimeout: () => const []);
  }

  Future<T> _change<T>(
    String id,
    Future<T> Function(PanelApi api) change,
    void Function() reload,
  ) async {
    try {
      return await change(await ref.read(panelApiProvider(id).future));
    } finally {
      reload();
    }
  }

  /// Reads an app's window again, as once it was installed, started or
  /// stopped from the app store.
  void appChanged(String id, String appId) {
    switch (appId) {
      case 'docker':
        _dockerChanged(id);
      case 'nginx' || 'caddy':
        ref.invalidate(panelSitesProvider(id, appId));
      case 'fail2ban':
        ref.invalidate(panelFail2banProvider(id));
      case 'vnstat':
        ref.invalidate(panelVnstatProvider(id));
      case 'iperf3':
        ref.invalidate(panelIperf3Provider(id));
      case 'claude-code' || 'codex':
        ref.invalidate(panelCodingAgentsProvider(id));
      case 'ufw':
        ref.invalidate(panelHostNetworkProvider(id));
    }
  }

  void _dockerChanged(String id) => ref
    ..invalidate(panelDockerProvider(id))
    ..invalidate(panelDockerStatsProvider(id));

  Future<void> runDockerAction(String id, String containerId, String action) =>
      _change(
        id,
        (api) => api.runDockerAction(containerId, action),
        () => _dockerChanged(id),
      );

  Future<void> removeDockerContainer(String id, String containerId) => _change(
    id,
    (api) => api.removeDockerContainer(containerId),
    () => _dockerChanged(id),
  );

  Future<void> removeDockerImage(String id, String imageId) => _change(
    id,
    (api) => api.removeDockerImage(imageId),
    () => _dockerChanged(id),
  );

  Future<int> pruneDocker(String id) =>
      _change(id, (api) => api.pruneDocker(), () => _dockerChanged(id));

  Future<PanelSite> createSite(String id, String server, PanelSiteInput site) =>
      _change(
        id,
        (api) => api.createSite(server, site),
        () => ref.invalidate(panelSitesProvider(id, server)),
      );

  Future<PanelSite> updateSite(
    String id,
    String server,
    String siteId,
    PanelSiteInput site,
  ) => _change(
    id,
    (api) => api.updateSite(server, siteId, site),
    () => ref.invalidate(panelSitesProvider(id, server)),
  );

  Future<void> deleteSite(String id, String server, String siteId) => _change(
    id,
    (api) => api.deleteSite(server, siteId),
    () => ref.invalidate(panelSitesProvider(id, server)),
  );

  Future<void> reloadSites(String id, String server) => _change(
    id,
    (api) => api.reloadSites(server),
    () => ref.invalidate(panelSitesProvider(id, server)),
  );

  void _entryChanged(String id, String path) => ref
    ..invalidate(panelFolderProvider(id, posix.dirname(path)))
    ..invalidate(panelFolderProvider(id, path))
    ..invalidate(panelTextFileProvider(id, path));

  Future<String> saveTextFile(
    String id,
    String path, {
    required String text,
    String revision = '',
  }) => _change(
    id,
    (api) => api.saveTextFile(path, text: text, revision: revision),
    () => _entryChanged(id, path),
  );

  Future<void> createFolder(String id, String path) => _change(
    id,
    (api) => api.createFolder(path),
    () => _entryChanged(id, path),
  );

  Future<void> moveFile(String id, String from, String to) =>
      _change(id, (api) => api.moveFile(from, to), () {
        _entryChanged(id, from);
        _entryChanged(id, to);
      });

  Future<void> deleteFile(String id, String path, {bool recursive = false}) =>
      _change(
        id,
        (api) => api.deleteFile(path, recursive: recursive),
        () => _entryChanged(id, path),
      );

  Future<void> uploadFile(
    String id,
    File source,
    String path, {
    bool overwrite = false,
    PanelTransferProgress? onProgress,
    PanelTransferCancel? cancel,
  }) => _transfer(
    cancel,
    (cancel) => _change(
      id,
      (api) => api.uploadFile(
        source,
        path,
        overwrite: overwrite,
        onProgress: onProgress,
        cancel: cancel,
      ),
      () => _entryChanged(id, path),
    ),
  );

  Future<void> downloadFile(
    String id,
    String path,
    File target, {
    PanelTransferProgress? onProgress,
    PanelTransferCancel? cancel,
  }) => _transfer(
    cancel,
    (cancel) async => (await ref.read(
      panelApiProvider(id).future,
    )).downloadFile(path, target, onProgress: onProgress, cancel: cancel),
  );

  Future<void> unbanAddress(String id, String ip) => _change(
    id,
    (api) => api.unbanAddress(ip),
    () => ref.invalidate(panelFail2banProvider(id)),
  );

  Future<PanelFail2ban> updateFail2ban(
    String id,
    PanelFail2banSettings settings,
  ) => _change(
    id,
    (api) => api.updateFail2ban(settings),
    () => ref.invalidate(panelFail2banProvider(id)),
  );

  Future<PanelIperf3Listener> listenIperf3(String id) => _change(
    id,
    (api) async => _reachable(ref, id, await api.listenIperf3())!,
    () => ref.invalidate(panelIperf3Provider(id)),
  );

  Future<void> stopIperf3(String id) => _change(
    id,
    (api) => api.stopIperf3(),
    () => ref.invalidate(panelIperf3Provider(id)),
  );

  Future<PanelIperf3Result> runIperf3(
    String id,
    String host,
    int port, {
    bool reverse = false,
  }) async => (await ref.read(
    panelApiProvider(id).future,
  )).runIperf3(host, port, reverse: reverse);

  Future<void> endProcess(
    String id,
    PanelHostProcess process, {
    bool force = false,
  }) => _change(
    id,
    (api) => api.endProcess(process, force: force),
    () => ref.invalidate(panelProcessesProvider(id)),
  );

  Future<void> openPort(String id, int port, String proto) => _change(
    id,
    (api) => api.openPort(port, proto),
    () => ref.invalidate(panelHostNetworkProvider(id)),
  );

  Future<void> closePort(String id, PanelFirewallPort port) => _change(
    id,
    (api) => api.closePort(port),
    () => ref.invalidate(panelHostNetworkProvider(id)),
  );

  Future<PanelNetworkBoost> setNetworkBoost(String id, bool on) => _change(
    id,
    (api) => api.setNetworkBoost(on),
    () => ref.invalidate(panelHostNetworkProvider(id)),
  );

  Future<void> setCodingAgentModel(String id, String agentId, String model) =>
      _change(
        id,
        (api) => api.setCodingAgentModel(agentId, model),
        () => ref.invalidate(panelCodingAgentsProvider(id)),
      );

  Future<void> saveGraphLayout(String id, PanelGraphLayout layout) => _change(
    id,
    (api) => api.saveGraphLayout(layout),
    () => ref.invalidate(panelGraphLayoutProvider(id)),
  );
}
