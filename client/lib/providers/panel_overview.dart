import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/panel_overview.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'generated/panel_overview.g.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Null from a panel too old to report on its host.
@Riverpod(retry: _noRetry)
Future<PanelHostHealth?> panelHostHealth(Ref ref, String id) async {
  final api = await ref.watch(panelApiProvider(id).future);
  try {
    return await api.hostHealth();
  } on PanelException catch (error) {
    if (error.isOutdated) {
      return null;
    }
    rethrow;
  }
}

class PanelServerReport {
  const PanelServerReport({
    this.overview,
    this.issues = const [],
    this.warnings = const [],
  });

  final PanelOverview? overview;
  final List<PanelServerIssue> issues;
  final List<PanelHostIssue> warnings;

  bool get needsAttention => issues.isNotEmpty;
}

bool _answered(AsyncValue<Object?> answer) =>
    answer.hasValue || (answer.hasError && !answer.isLoading);

/// Waits for every answer, or a failure, keeping the last report meanwhile.
@riverpod
class PanelServerCheck extends _$PanelServerCheck {
  @override
  PanelServerReport? build(String id) {
    final overview = ref.watch(panelOverviewProvider(id));
    final reach = ref.watch(panelReachStatusProvider(id));
    final host = ref.watch(panelHostHealthProvider(id));
    if (overview.error case final error?) {
      return PanelServerReport(
        issues: panelServerFindings(error: error).issues,
      );
    }
    final value = overview.value;
    if (value == null || !_answered(reach) || !_answered(host)) {
      return stateOrNull;
    }
    final (:issues, :warnings) = panelServerFindings(
      engine: value.engine,
      reach: reach.value,
      host: host.value,
    );
    return PanelServerReport(
      overview: value,
      issues: issues,
      warnings: warnings,
    );
  }
}

@riverpod
({int ok, int attention}) panelServersSummary(Ref ref) {
  var ok = 0;
  var attention = 0;
  for (final server in ref.watch(panelServersProvider)) {
    final check = ref.watch(panelServerCheckProvider(server.id));
    if (check == null) {
      continue;
    }
    if (check.needsAttention) {
      attention++;
    } else {
      ok++;
    }
  }
  return (ok: ok, attention: attention);
}
