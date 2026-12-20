import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/profiles/panel/attacks_regions.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

const _otherKindColor = Color(0xFF7F95B0);

/// The panel's palette, so a kind keeps its color between the web and here.
Color attackKindColor(String kind, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return switch (kind) {
    'ssh_login' => dark ? const Color(0xFF3F80D0) : const Color(0xFF2F6FB5),
    'ssh_invalid_user' =>
      dark ? const Color(0xFFC57A2A) : const Color(0xFFC77521),
    'ssh_scan' => dark ? const Color(0xFFC9508A) : const Color(0xFFB83A73),
    'line_probe' => dark ? const Color(0xFF8478DA) : const Color(0xFF887CD4),
    'line_bad_auth' => dark ? const Color(0xFF22967F) : const Color(0xFF26988A),
    _ => _otherKindColor,
  };
}

String attackKindLabel(AppLocalizations appLocalizations, String kind) {
  return switch (kind) {
    'ssh_login' => appLocalizations.panelAttackKindSshLogin,
    'ssh_invalid_user' => appLocalizations.panelAttackKindSshInvalidUser,
    'ssh_scan' => appLocalizations.panelAttackKindSshScan,
    'line_probe' => appLocalizations.panelAttackKindLineProbe,
    'line_bad_auth' => appLocalizations.panelAttackKindLineBadAuth,
    _ => kind,
  };
}

String? attackKindDescription(AppLocalizations appLocalizations, String kind) {
  return switch (kind) {
    'ssh_login' => appLocalizations.panelAttackKindSshLoginDesc,
    'ssh_invalid_user' => appLocalizations.panelAttackKindSshInvalidUserDesc,
    'ssh_scan' => appLocalizations.panelAttackKindSshScanDesc,
    'line_probe' => appLocalizations.panelAttackKindLineProbeDesc,
    'line_bad_auth' => appLocalizations.panelAttackKindLineBadAuthDesc,
    _ => null,
  };
}

int _kindRank(String kind) {
  final index = panelAttackKinds.indexOf(kind);
  return index < 0 ? panelAttackKinds.length : index;
}

/// Known kinds in the panel's order, then the rest by name.
List<T> sortAttackKinds<T>(Iterable<T> items, String Function(T) kindOf) {
  return items.toList()..sort((a, b) {
    final byRank = _kindRank(kindOf(a)).compareTo(_kindRank(kindOf(b)));
    return byRank != 0 ? byRank : kindOf(a).compareTo(kindOf(b));
  });
}

String attackCount(int count) => count >= 10000 ? count.compact : '$count';

String attackTimeText(DateTime? time) => time?.showMinute ?? '—';

/// A registry's two-letter code as its flag and name; other text as it came.
String attackCountryText(AppLocalizations appLocalizations, String country) {
  final flag = country.countryFlagEmoji;
  if (flag == country) {
    return country;
  }
  final name = attackRegionName(country, appLocalizations.localeName);
  return '$flag ${name ?? country}';
}

String attackerOrigin(
  AppLocalizations appLocalizations,
  PanelAttacker attacker, {
  required bool lookupEnabled,
}) {
  if (attacker.lookedUp) {
    return [
      attacker.country.isEmpty
          ? appLocalizations.unknown
          : attackCountryText(appLocalizations, attacker.country),
      attacker.network,
    ].where((part) => part.isNotEmpty).join(' · ');
  }
  if (!lookupEnabled) {
    return '—';
  }
  return attacker.lookupError.isEmpty
      ? appLocalizations.panelAttackLookupPending
      : appLocalizations.panelAttackLookupFailed;
}

class AttackKindSwatch extends StatelessWidget {
  const AttackKindSwatch({super.key, required this.kind, this.size = 10});

  final String kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: attackKindColor(kind, context.colorScheme.brightness),
        shape: AppShape.all(AppCorner.xs / 2),
      ),
      child: SizedBox.square(dimension: size),
    );
  }
}

/// The kinds an address tried, each with its count.
class AttackKindTags extends StatelessWidget {
  const AttackKindTags({super.key, required this.kinds});

  final List<PanelAttackKindCount> kinds;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final style = context.listCaptionStyle.toTabular;
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final count in sortAttackKinds(kinds, (count) => count.kind))
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              AttackKindSwatch(kind: count.kind, size: 8),
              Text(
                '${attackKindLabel(appLocalizations, count.kind)} '
                '${attackCount(count.hits)}',
                style: style,
              ),
            ],
          ),
      ],
    );
  }
}
