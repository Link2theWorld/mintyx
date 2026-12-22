import 'package:collection/collection.dart';
import 'package:fl_clash/core/concord/udp_pair.dart';
import 'package:fl_clash/models/models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'panel.dart';
import 'panel_admin.dart';

part 'generated/exit_hops.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

@riverpod
String? panelServerAt(Ref ref, String host) => host.isEmpty
    ? null
    : ref
          .watch(panelServersProvider)
          .firstWhereOrNull(
            (server) => normalizeServerHost(server.host) == host,
          )
          ?.id;

/// The exits the line [node] connects to hands its traffic on through, nearest
/// first, as the panel of [serverId] has them; empty where it has no such line.
@Riverpod(retry: _noRetry)
Future<List<PanelExit>> exitHops(Ref ref, String serverId, Proxy node) async {
  final (lines, exits) = (
    ref.watch(panelLinesProvider(serverId).future),
    ref.watch(panelExitsProvider(serverId).future),
  );
  final [found as List<PanelLine>, known as List<PanelExit>] =
      await Future.wait([lines, exits]);
  final line = found.firstWhereOrNull(
    (line) =>
        line.port == node.port &&
        line.protocol.startsWith(node.type.toLowerCase()),
  );
  if (line == null || !ref.mounted) return const [];
  var next =
      line.exitId ??
      (await ref.watch(panelRulesProvider(serverId).future)).fallbackExitId;
  final hops = <PanelExit>[];
  while (true) {
    final exit = known.firstWhereOrNull((exit) => exit.id == next);
    if (exit == null || hops.contains(exit)) return hops;
    hops.add(exit);
    next = exit.nextId;
  }
}
