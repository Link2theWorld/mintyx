import 'package:fl_clash/common/ai_software.dart';

typedef AiAway = ({AiVendor vendor, Duration span});

class AwayWork {
  static const _awayAfter = Duration(minutes: 10);
  static const _worthTelling = Duration(hours: 1);
  static const _toldFor = Duration(hours: 24);

  /// A gap between looks beyond this is a computer that slept.
  static const _longestStep = Duration(minutes: 3);

  DateTime? _lookedAt;
  final _spans = <AiVendor, Duration>{};
  AiAway? _last;
  DateTime? _lastAt;

  void look({
    required DateTime now,
    required Duration? idle,
    required Iterable<AiVendor> working,
  }) {
    final before = _lookedAt;
    _lookedAt = now;
    if (idle == null || idle < _awayAfter) {
      _spans.clear();
      return;
    }
    if (before == null) return;
    final step = now.difference(before);
    if (step.isNegative || step > _longestStep) return;
    for (final vendor in working) {
      final span = _spans[vendor] = (_spans[vendor] ?? Duration.zero) + step;
      final last = _last;
      // One stretch gives way to a later one, not to a shorter one within it.
      if (span < _worthTelling ||
          last != null && _isSameStretch(now, idle) && last.span > span) {
        continue;
      }
      _last = (vendor: vendor, span: span);
      _lastAt = now;
    }
  }

  bool _isSameStretch(DateTime now, Duration idle) =>
      _lastAt?.isAfter(now.subtract(idle)) ?? false;

  AiAway? recent(DateTime now) {
    final at = _lastAt;
    return at == null || now.difference(at) > _toldFor ? null : _last;
  }
}

class LockedWork {
  static const _worthTelling = Duration(minutes: 10);
  static const _toldFor = Duration(hours: 24);
  static const _longestStep = Duration(minutes: 3);

  DateTime? _lookedAt;
  DateTime? _stretchStart;
  final _spans = <AiVendor, Duration>{};
  AiAway? _last;
  DateTime? _lastAt;

  void look({
    required DateTime now,
    required bool isScreenLocked,
    required Iterable<AiVendor> working,
  }) {
    final before = _lookedAt;
    _lookedAt = now;
    if (!isScreenLocked) {
      _spans.clear();
      _stretchStart = null;
      return;
    }
    _stretchStart ??= now;
    if (before == null) return;
    final step = now.difference(before);
    if (step.isNegative || step > _longestStep) return;
    for (final vendor in working) {
      final span = _spans[vendor] = (_spans[vendor] ?? Duration.zero) + step;
      final last = _last;
      if (span < _worthTelling ||
          last != null && _isSameStretch() && last.span > span) {
        continue;
      }
      _last = (vendor: vendor, span: span);
      _lastAt = now;
    }
  }

  bool _isSameStretch() {
    final at = _lastAt;
    final start = _stretchStart;
    return at != null && start != null && !at.isBefore(start);
  }

  AiAway? recent(DateTime now) {
    final at = _lastAt;
    return at == null || now.difference(at) > _toldFor ? null : _last;
  }
}
