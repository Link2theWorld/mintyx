import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';

/// Codes of a program that ended by itself or left when asked to.
const _calmExits = {0, 130, 143};
const _killedExit = 137;

final _span = RegExp(
  r'\b(Less than a second|(\d+|About an?) '
  r'(second|minute|hour|day|week|month|year)s?)\b',
  caseSensitive: false,
);
final _exit = RegExp(r'^(?:Exited|Restarting) \((-?\d+)\)');

/// The seconds, minutes and hours Docker counts in reach two days.
const _recentUnits = {'second', 'minute', 'hour'};

typedef PanelDockerState = ({
  PanelSoftwareStatus status,

  /// For how long it has run or been down; "" where Docker did not say.
  String detail,
  bool troubled,
});

/// Docker's own wording of how long ago something was, put in the user's.
String? _spanText(AppLocalizations l, RegExpMatch? match) {
  if (match == null) {
    return null;
  }
  final count = int.tryParse(match.group(2) ?? '') ?? 1;
  return switch (match.group(3)?.toLowerCase()) {
    'minute' => l.panelSpanMinutes(count),
    'hour' => l.panelSpanHours(count),
    'day' => l.panelSpanDays(count),
    'week' => l.panelSpanWeeks(count),
    'month' => l.panelSpanMonths(count),
    'year' => l.panelSpanYears(count),
    _ => l.panelSpanUnderMinute,
  };
}

PanelDockerState panelDockerState(
  AppLocalizations l,
  PanelDockerContainer container,
) {
  final PanelDockerContainer(:state, :status, :health) = container;
  final match = _span.firstMatch(status);
  final span = _spanText(l, match);
  final code = int.tryParse(_exit.firstMatch(status)?.group(1) ?? '');
  switch (state) {
    case 'running':
      return (
        status: switch (health) {
          'unhealthy' => (text: l.panelDockerUnhealthy, tone: PanelTone.warn),
          'starting' => (text: l.panelDockerWarming, tone: PanelTone.neutral),
          _ => (text: l.running, tone: PanelTone.good),
        },
        detail: span == null ? '' : l.panelDockerUpFor(span),
        troubled: health == 'unhealthy',
      );
    case 'exited':
      final failed =
          code != null && code != _killedExit && !_calmExits.contains(code);
      final unit = match?.group(3)?.toLowerCase() ?? 'second';
      return (
        status: failed
            ? (text: l.panelDockerCrashed, tone: PanelTone.bad)
            : (text: l.panelAppStatusStopped, tone: PanelTone.neutral),
        detail: span == null
            ? (failed ? l.panelDockerErrorCode(code) : '')
            : failed
            ? l.panelDockerFailedFor(span, code)
            : code == _killedExit
            ? l.panelDockerKilledFor(span)
            : l.panelDockerDownFor(span),
        troubled: failed && _recentUnits.contains(unit),
      );
    case 'restarting':
      return (
        status: (text: l.panelDockerRestarting, tone: PanelTone.warn),
        detail: code == null || code == 0 ? '' : l.panelDockerErrorCode(code),
        troubled: true,
      );
    case 'dead':
      return (
        status: (text: l.panelDockerBroken, tone: PanelTone.bad),
        detail: '',
        troubled: true,
      );
  }
  return (
    status: (
      text: switch (state) {
        'paused' => l.panelDockerPaused,
        'created' => l.panelDockerNeverRan,
        'removing' => l.panelDockerRemoving,
        _ => state,
      },
      tone: PanelTone.neutral,
    ),
    detail: '',
    troubled: false,
  );
}

String panelDockerBusyText(AppLocalizations l, String action) =>
    action == 'remove' ? l.panelDockerRemoving : panelAppBusyText(l, action);

/// Compose names a container after its project and a running number, which the
/// list already says or nobody needs.
String panelDockerName(PanelDockerContainer container) {
  final PanelDockerContainer(:name, :project, :id) = container;
  if (project.isNotEmpty) {
    for (final joint in const ['-', '_']) {
      if (name.startsWith('$project$joint') && name.endsWith('${joint}1')) {
        final start = project.length + 1;
        final end = name.length - 2;
        if (end > start) {
          return name.substring(start, end);
        }
      }
    }
  }
  return name.isEmpty ? id.substring(0, id.length < 12 ? id.length : 12) : name;
}
