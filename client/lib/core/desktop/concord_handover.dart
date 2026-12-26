import 'dart:async';

import 'package:fl_clash/common/print.dart';
import 'package:fl_clash/enum/enum.dart';

import 'concord_rpc.dart';
import 'concord_run_profile.dart';
import 'concord_session_rpc.dart';
import 'concord_transport.dart';

/// Ends the connections that cannot go on under a profile applied to a run.
final class ConcordHandover {
  final ConcordStreamRpc _rpc;
  ConcordSubscription? _open;

  ConcordHandover(this._rpc);

  /// The Core lists a connection once it is up, so one that was being dialled
  /// at [appliedAt] is still watched for.
  Future<void> run(
    ConcordRunProfile was,
    ConcordRunProfile next, {
    required DateTime appliedAt,
  }) async {
    cancel();
    try {
      final snapshot = await _rpc.call('proxy.groups');
      final change = ConcordRunChange(was, next, {
        for (final group in (snapshot['groups'] as List).cast<ConcordJson>())
          group['name']: group,
      });
      Future<void> end(Object? connections) async {
        final ids = [
          for (final connection
              in (connections as List? ?? const []).cast<ConcordJson>())
            if (!_routedAt(connection).isAfter(appliedAt) &&
                !change.keeps(connection))
              connection['id'],
        ];
        if (ids.isNotEmpty) await _rpc.call('connection.close', {'ids': ids});
      }

      final open = _open = await _rpc.subscribe(
        'connection.watch',
        params: const {'counters': false},
      );
      open.batches.listen((batch) {
        for (final delta in batch.items.cast<ConcordJson>()) {
          unawaited(end(delta['opened']).catchError(_log));
        }
      });
      Timer(concordTimeout, () => unawaited(open.cancel()));
      await end((open.snapshot as ConcordJson)['connections']);
    } catch (error) {
      _log(error);
      await _rpc.call('connection.close', const {'all': true});
    }
  }

  void cancel() {
    unawaited(_open?.cancel());
    _open = null;
  }
}

void _log(Object error) => commonPrint.log(
  'Concord handover: ${compactError(error)}',
  logLevel: LogLevel.warning,
);

DateTime _routedAt(ConcordJson connection) =>
    DateTime.fromMillisecondsSinceEpoch(switch (connection['timing']) {
      {'accepted': final int accepted, 'routed': final int micros} =>
        accepted + micros ~/ 1000,
      _ => connection['start'] as int? ?? 0,
    });
