import 'package:fl_clash/common/ai_software.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';

export 'package:fl_clash/common/ai_software.dart' show AiCallKind, AiVendor;

enum AiRisk { none, caution, danger }

@immutable
class AiCaller {
  const AiCaller({
    required this.name,
    required this.path,
    required this.kind,
    required this.vendors,
    required this.times,
  });

  final String name;

  final String path;
  final AiCallKind kind;
  final Set<AiVendor> vendors;

  /// At least this often: requests close together on one connection look like
  /// one from outside.
  final int times;

  AiRisk get risk => switch (kind) {
    AiCallKind.relay => AiRisk.danger,
    // Google suspends accounts over this; the others mostly slow it down.
    AiCallKind.quota =>
      vendors.contains(AiVendor.antigravity) ? AiRisk.danger : AiRisk.caution,
    _ => AiRisk.none,
  };

  @override
  bool operator ==(Object other) =>
      other is AiCaller &&
      other.name == name &&
      other.path == path &&
      other.kind == kind &&
      other.times == times &&
      setEquals(other.vendors, vendors);

  @override
  int get hashCode =>
      Object.hash(name, path, kind, times, Object.hashAllUnordered(vendors));
}

class _Line {
  _Line(this.caller, this.vendor, this.sent, this.movedAt);

  final _Tally caller;
  final AiVendor vendor;
  int sent;
  DateTime movedAt;
}

class _Tally {
  _Tally(this.software, this.path);

  final AiSoftware software;
  final String path;
  final calls = <(DateTime, AiVendor)>[];
}

class AiCallMeter {
  static const window = Duration(minutes: 10);

  /// A connection kept open answers a second request only after a pause this
  /// long, or the two are taken for one.
  static const _pause = Duration(seconds: 15);

  /// A keep-alive ping weighs less, the smallest request more.
  static const _leastRequest = 60;

  final _lines = <String, _Line>{};
  final _tallies = <String, _Tally>{};

  bool opened(TrackerInfo connection, DateTime now) {
    if (connection.failure != null) return false;
    final metadata = connection.metadata;
    final vendor = aiVendorOf(metadata.host);
    if (vendor == null) return false;
    final software = aiSoftwareOf(metadata.process, metadata.processPath);
    if (software == null) return false;
    final tally = _tallies[software.name] ??= _Tally(
      software,
      metadata.processPath.isEmpty ? metadata.process : metadata.processPath,
    );
    tally.calls.add((now, vendor));
    if (connection.isActive) {
      _lines[connection.id] = _Line(tally, vendor, connection.upload, now);
    }
    return true;
  }

  bool moved(String id, RequestTraffic traffic, DateTime now) {
    final line = _lines[id];
    if (line == null || traffic.upload <= line.sent) return false;
    final isRequest =
        now.difference(line.movedAt) >= _pause &&
        traffic.upload - line.sent >= _leastRequest;
    line
      ..sent = traffic.upload
      ..movedAt = now;
    if (isRequest) line.caller.calls.add((now, line.vendor));
    return isRequest;
  }

  void closed(String id) => _lines.remove(id);

  void closedAll() => _lines.clear();

  List<AiCaller> recent(DateTime now) {
    final callers = <AiCaller>[];
    _tallies.removeWhere((name, tally) {
      tally.calls.removeWhere((call) => now.difference(call.$1) > window);
      if (tally.calls.isEmpty) {
        return !_lines.values.any((line) => line.caller == tally);
      }
      final software = tally.software;
      final vendors = {for (final (_, vendor) in tally.calls) vendor};
      callers.add(
        AiCaller(
          name: name,
          path: tally.path,
          kind: software.kindFor(vendors),
          vendors: vendors,
          times: tally.calls.length,
        ),
      );
      return false;
    });
    return callers..sort((a, b) {
      final risk = b.risk.index.compareTo(a.risk.index);
      if (risk != 0) return risk;
      final times = b.times.compareTo(a.times);
      return times != 0 ? times : a.name.compareTo(b.name);
    });
  }
}
