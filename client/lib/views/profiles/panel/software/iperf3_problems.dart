import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_tester.dart';

/// [outdated] when only a newer Mintyx on the other server helps.
typedef PanelSpeedProblem = ({String title, String? message, bool outdated});

PanelSpeedProblem _problem(
  String title, [
  String? message,
  bool outdated = false,
]) => (title: title, message: message, outdated: outdated);

/// Why the server named [name] cannot be asked to take part.
PanelSpeedProblem panelSpeedPeerProblem(
  AppLocalizations l,
  String name,
  Object error,
) => switch (error) {
  PanelException(isOutdated: true) => _problem(
    l.panelSpeedPeerOutdated(name),
    null,
    true,
  ),
  // It answered, only not with a yes.
  PanelException(status: > 0) => _problem(
    l.panelSpeedFailed,
    '$name: ${userFacingErrorMessage(error, l)}',
  ),
  _ => _problem(
    l.panelSpeedPeerOffline(name),
    userFacingErrorMessage(error, l),
  ),
};

PanelSpeedProblem panelSpeedProblem(
  AppLocalizations l,
  PanelSpeedTarget target,
  Object error,
) {
  final blocked = _problem(
    l.panelSpeedBlocked,
    target.serverId == null
        ? l.panelSpeedBlockedAddressTip
        : l.panelSpeedBlockedServerTip(target.name),
  );
  return switch (error) {
    PanelSpeedPeerException(:final cause) => panelSpeedPeerProblem(
      l,
      target.name,
      cause,
    ),
    PanelException(code: 'conflict', field: 'job') => _problem(
      l.panelSpeedJobBusy,
      l.panelSpeedBusyTip,
    ),
    PanelException(status: 400, field: 'host', :final message) =>
      message.contains('not this server')
          ? _problem(l.panelSpeedSelf, l.panelSpeedSelfTip)
          : _problem(l.panelSpeedUnknownHost, l.panelSpeedUnknownHostTip),
    PanelException(code: 'tool', :final message) => _toolProblem(
      l,
      message.toLowerCase(),
      blocked: blocked,
      paired: target.serverId != null,
    ),
    _ => _problem(l.panelSpeedFailed, userFacingErrorMessage(error, l)),
  };
}

/// iPerf3 only explains itself in words.
PanelSpeedProblem _toolProblem(
  AppLocalizations l,
  String said, {
  required PanelSpeedProblem blocked,
  required bool paired,
}) {
  bool says(List<String> words) => words.any(said.contains);
  if (says(const ['lookup', 'no such host', 'no address'])) {
    return _problem(l.panelSpeedUnknownHost, l.panelSpeedUnknownHostTip);
  }
  if (says(const ['busy running'])) {
    return _problem(l.panelSpeedBusy, l.panelSpeedBusyTip);
  }
  // A paired server was just told to wait, so a firewall is what refuses.
  // Something other than iPerf3 takes the connection and drops it.
  if (says(const ['refused', 'closed unexpectedly']) && !paired) {
    return _problem(l.panelSpeedRefused, l.panelSpeedRefusedTip);
  }
  if (says(const [
    'refused',
    'closed unexpectedly',
    'timed out',
    'timeout',
    'no result',
    'no route',
    'unreachable',
  ])) {
    return blocked;
  }
  return _problem(l.panelSpeedFailed, said);
}
