import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/attacks_regions.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/fail2ban_rules.dart';
import 'package:fl_clash/views/profiles/panel/software/fail2ban_settings.dart';
import 'package:fl_clash/views/profiles/panel/software/software_slivers.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _reloadInterval = Duration(seconds: 30);

/// As many as the panel hands out at once.
const _originLimit = 200;

class PanelFail2banWindow extends ConsumerWidget {
  const PanelFail2banWindow({
    super.key,
    required this.serverId,
    this.onOpenTerminal,
  });

  final String serverId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    return PanelSoftwareWindow(
      serverId: serverId,
      appId: 'fail2ban',
      onOpenTerminal: onOpenTerminal,
      onRefresh: () => ref
        ..invalidate(panelFail2banProvider(serverId))
        ..invalidate(panelHostNetworkProvider(serverId)),
      tabs: [
        (
          label: l.overview,
          builder: (_) => _Fail2banTab(
            serverId: serverId,
            builder: (state, notice) => _Overview(state: state, notice: notice),
          ),
        ),
        (
          label: l.panelBanList,
          builder: (_) => _Fail2banTab(
            serverId: serverId,
            builder: (state, _) => _Banned(serverId: serverId, state: state),
          ),
        ),
        (
          label: l.settings,
          builder: (_) => _Fail2banTab(
            serverId: serverId,
            builder: (state, notice) => state.settings.editable
                ? PanelBanSettings(
                    serverId: serverId,
                    saved: state.settings,
                    notice: notice,
                  )
                : PanelBanSettingsView(settings: state.settings),
          ),
        ),
      ],
    );
  }
}

/// A tab over what fail2ban is doing, read again while it is in view.
class _Fail2banTab extends ConsumerStatefulWidget {
  const _Fail2banTab({required this.serverId, required this.builder});

  final String serverId;

  /// The notice says that SSH answers on a port fail2ban does not guard.
  final Widget Function(PanelFail2ban state, Widget? notice) builder;

  @override
  ConsumerState<_Fail2banTab> createState() => _Fail2banTabState();
}

class _Fail2banTabState extends ConsumerState<_Fail2banTab>
    with WidgetsBindingObserver, ActivePollingMixin<_Fail2banTab> {
  @override
  Duration get pollInterval => _reloadInterval;

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) =>
      ref.refresh(panelFail2banProvider(widget.serverId).future);

  Widget? _portNotice(PanelFail2banSettings settings) {
    final network = ref.watch(panelHostNetworkProvider(widget.serverId));
    final server = ref.watch(panelServerProvider(widget.serverId));
    if (network.isLoading && !network.hasValue) {
      return null;
    }
    final paired = server != null && server.isSsh ? server.sshPort : null;
    final missing = panelUnguardedPorts(
      settings.port,
      panelSshPorts(network.value, paired),
    );
    return missing.isEmpty
        ? null
        : _PortNotice(
            serverId: widget.serverId,
            settings: settings,
            missing: missing,
          );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return PanelSoftwareContent(
      serverId: widget.serverId,
      value: ref.watch(panelFail2banProvider(widget.serverId)),
      onRetry: () => ref.invalidate(panelFail2banProvider(widget.serverId)),
      builder: (state) => state.running
          ? widget.builder(state, _portNotice(state.settings))
          : PanelSoftwarePage(
              children: [
                PanelEmptyState(
                  picture: const _Shield(guarding: false),
                  title: l.panelBanOff,
                  message: l.panelBanOffTip,
                ),
              ],
            ),
    );
  }
}

class _Shield extends StatelessWidget {
  const _Shield({this.guarding = true});

  final bool guarding;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return SizedBox.square(
      dimension: 76,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: guarding
              ? colorScheme.successContainer
              : colorScheme.warningContainer,
          shape: AppShape.circle,
        ),
        child: Center(
          child: GlyphIcon(
            guarding ? AppGlyphs.verified : AppGlyphs.vpn,
            size: 42,
            fill: 1,
            color: guarding ? colorScheme.success : colorScheme.warning,
          ),
        ),
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.state, this.notice});

  final PanelFail2ban state;
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final guarding = notice == null;
    return PanelSoftwarePage(
      children: [
        ?notice,
        Card(
          inert: true,
          radius: AppCorner.lg,
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              spacing: 18,
              children: [
                _Shield(guarding: guarding),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        guarding ? l.panelBanOn : l.panelBanOff,
                        style: AppTextStyle.title2.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      if (guarding)
                        Text(
                          panelBanRuleText(l, state.settings),
                          style: AppTextStyle.subheadline
                              .of(context)
                              .copyWith(
                                color: context.colorScheme.onSurfaceVariant,
                              ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        PanelCardGrid(
          children: [
            PanelStatCard(
              glyph: AppGlyphs.block,
              title: l.panelBanNow,
              value: '${state.bannedNow}',
            ),
            PanelStatCard(
              glyph: AppGlyphs.verified,
              title: l.panelBanTotal,
              value: '${state.bannedTotal}',
              caption: l.panelBanSinceStart,
            ),
            PanelStatCard(
              glyph: AppGlyphs.password,
              title: l.panelAuditActionLoginFail,
              value: '${state.failedTotal}',
              caption: state.failedNow > 0
                  ? l.panelBanWatching(state.failedNow)
                  : l.panelBanSinceStart,
            ),
          ],
        ),
        if (state.days.isNotEmpty)
          PanelBlock(
            title: l.panelBanDaily,
            detail: l.panelAttackTrend(state.days.length),
            child: PanelBarChart(
              height: 170,
              format: (value) => '${value.round()}',
              bars: [
                for (final day in state.days)
                  PanelBar(
                    label: _shortDate(day.date),
                    title: day.date,
                    values: [day.bans],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// `2026-12-03` as `12/3`.
String _shortDate(String date) =>
    date.split('-').skip(1).map((part) => int.tryParse(part) ?? part).join('/');

class _PortNotice extends ConsumerStatefulWidget {
  const _PortNotice({
    required this.serverId,
    required this.settings,
    required this.missing,
  });

  final String serverId;
  final PanelFail2banSettings settings;
  final Set<int> missing;

  @override
  ConsumerState<_PortNotice> createState() => _PortNoticeState();
}

class _PortNoticeState extends ConsumerState<_PortNotice> {
  var _fixing = false;

  Future<void> _fix() async {
    final settings = widget.settings;
    setState(() => _fixing = true);
    final fixed = await panelRun(() async {
      await ref
          .read(panelDeskProvider.notifier)
          .updateFail2ban(
            widget.serverId,
            settings.copyWith(
              port: panelGuardedPortsWith(settings.port, widget.missing),
            ),
          );
    });
    if (fixed && mounted) {
      dialogs.showBanner(
        context.appLocalizations.panelBanSaved,
        level: BannerLevel.success,
      );
      await ref
          .read(panelFail2banProvider(widget.serverId).future)
          .then<void>((_) {}, onError: (Object _) {});
    }
    if (mounted) {
      setState(() => _fixing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return PanelNotice(
      title: l.panelBanPort,
      message: l.panelBanPortTip(
        widget.missing.join(', '),
        widget.settings.port.split(',').join(', '),
      ),
      action: widget.settings.editable
          ? TonalButton(
              glyph: _fixing ? null : AppGlyphs.wrench,
              label: _fixing ? l.panelBanSaving : l.panelBanPortFix,
              onPressed: _fixing ? null : () => unawaited(_fix()),
            )
          : null,
    );
  }
}

class _Banned extends ConsumerStatefulWidget {
  const _Banned({required this.serverId, required this.state});

  final String serverId;
  final PanelFail2ban state;

  @override
  ConsumerState<_Banned> createState() => _BannedState();
}

/// Ticks once a second for the countdowns, and reads the list again once one
/// of them has run out.
class _BannedState extends ConsumerState<_Banned>
    with WidgetsBindingObserver, ActivePollingMixin<_Banned> {
  static const _grace = Duration(seconds: 2);
  static const _expiryReload = Duration(seconds: 5);

  final _releasing = <String>{};
  var _now = DateTime.now();
  DateTime? _reloadedAt;

  @override
  Duration get pollInterval => const Duration(seconds: 1);

  @override
  Future<void> poll(PollGuard isCurrent) async {
    final now = DateTime.now();
    setState(() => _now = now);
    final reloadedAt = _reloadedAt;
    final ranOut = widget.state.addresses.any((address) {
      final until = address.until;
      return until != null && now.isAfter(until.add(_grace));
    });
    final provider = panelFail2banProvider(widget.serverId);
    if (ranOut &&
        (reloadedAt == null || now.difference(reloadedAt) > _expiryReload) &&
        !ref.read(provider).isLoading) {
      _reloadedAt = now;
      ref.invalidate(provider);
    }
  }

  Future<void> _release(String ip) async {
    final l = context.appLocalizations;
    setState(() => _releasing.add(ip));
    final released = await panelRun(
      () => ref
          .read(panelDeskProvider.notifier)
          .unbanAddress(widget.serverId, ip),
    );
    if (released) {
      dialogs.showBanner(l.panelBanReleased(ip), level: BannerLevel.success);
      if (mounted) {
        await ref
            .read(panelFail2banProvider(widget.serverId).future)
            .then<void>((_) {}, onError: (Object _) {});
      }
    }
    if (mounted) {
      setState(() => _releasing.remove(ip));
    }
  }

  Widget _row(PanelBannedAddress address, String country) {
    final l = context.appLocalizations;
    final muted = context.colorScheme.onSurfaceVariant;
    final flag = country.countryFlagEmoji;
    final region = attackRegionName(country, l.localeName);
    final ends = _endOf(l, address, _now);
    return DecorationListItem(
      key: ValueKey(address.ip),
      leading: SizedBox(
        width: 28,
        child: Center(
          child: flag == country
              ? GlyphIcon(AppGlyphs.proxies, size: 22, color: muted)
              : EmojiText(
                  flag,
                  maxLines: 1,
                  style: AppTextStyle.title3.of(context),
                ),
        ),
      ),
      title: Text(address.ip, style: const TextStyle().toTabular),
      subtitle: region == null && ends == null
          ? null
          : Wrap(
              spacing: 10,
              children: [
                if (region != null) Text(region),
                if (ends != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      GlyphIcon(AppGlyphs.clock, size: 13, color: muted),
                      Flexible(
                        child: Text(ends, style: const TextStyle().toTabular),
                      ),
                    ],
                  ),
              ],
            ),
      trailing: _releasing.contains(address.ip)
          ? const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: ActivityIndicator(size: 20),
            )
          : TonalButton(
              size: TonalButtonSize.compact,
              label: l.panelBanRelease,
              onPressed: () => unawaited(_release(address.ip)),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final addresses = widget.state.addresses;
    if (addresses.isEmpty) {
      return PanelSoftwarePage(
        children: [
          PanelEmptyState(picture: const _Shield(), title: l.panelBanListEmpty),
        ],
      );
    }
    final attackers = ref
        .watch(panelAttackersProvider(widget.serverId, limit: _originLimit))
        .value
        ?.attackers;
    final countries = {
      for (final attacker in attackers ?? const <PanelAttacker>[])
        attacker.ip: attacker.country,
    };
    return PanelSoftwareSlivers(
      slivers: [
        generateSliverSection(
          atTop: true,
          last: true,
          items: addresses,
          itemBuilder: (address) => _row(address, countries[address.ip] ?? ''),
        ),
      ],
    );
  }
}

/// Null where the server could not say when the block began or ends.
String? _endOf(AppLocalizations l, PanelBannedAddress address, DateTime now) {
  final until = address.until;
  if (until == null) {
    return address.since == null ? null : l.panelBanUntilForever;
  }
  final left = until.difference(now);
  if (left <= Duration.zero) {
    return l.panelBanUntilSoon;
  }
  final minutes = left.inMinutes % 60;
  final hours = left.inHours % 24;
  return l.panelBanUntil(
    left.inDays > 0
        ? l.panelHostUptimeDays(left.inDays, hours)
        : left.inHours > 0
        ? l.panelHostUptimeHours(hours, minutes)
        : left.inMinutes > 0
        ? l.panelHostUptimeMinutes(minutes)
        : l.secondsCount(left.inSeconds),
  );
}
