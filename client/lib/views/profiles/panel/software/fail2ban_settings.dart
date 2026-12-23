import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/fingerprint.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/fail2ban_rules.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _fewestTries = 2;
const _mostTries = 20;

/// The rules and the addresses they never touch, changed together: the server
/// takes about three seconds to put them in place.
class PanelBanSettings extends ConsumerStatefulWidget {
  const PanelBanSettings({
    super.key,
    required this.serverId,
    required this.saved,
    this.notice,
  });

  final String serverId;
  final PanelFail2banSettings saved;

  /// Over the settings, for what is wrong with them.
  final Widget? notice;

  @override
  ConsumerState<PanelBanSettings> createState() => _PanelBanSettingsState();
}

class _PanelBanSettingsState extends ConsumerState<PanelBanSettings> {
  late final OutboundIpProbe _probe;
  PanelFail2banSettings? _draft;
  var _customTime = false;
  var _saving = false;

  PanelFail2banSettings get _value => _draft ?? widget.saved;

  bool get _changed => !isSamePanelBanRule(_value, widget.saved);

  bool get _hasCustomTime =>
      _customTime || !panelBanPresets.contains(_value.banTimeSec);

  @override
  void initState() {
    super.initState();
    _probe = ref.read(outboundIpProbeProvider.notifier)..watch(routedOutbound);
  }

  @override
  void dispose() {
    _probe.unwatch(routedOutbound);
    super.dispose();
  }

  void _edit(PanelFail2banSettings value) => setState(() => _draft = value);

  void _undo() => setState(() {
    _draft = null;
    _customTime = false;
  });

  Future<bool> _leave() async {
    if (_saving) {
      return false;
    }
    final l = context.appLocalizations;
    return switch (await dialogs.showChoices<bool>(
      title: panelAppPurpose(l, 'fail2ban')!,
      message: TextSpan(text: l.saveChanges),
      choices: [(false, l.panelFilesDiscard), (true, l.save)],
    )) {
      true => _save(),
      false => true,
      null => false,
    };
  }

  /// True once the server took the settings.
  Future<bool> _save() async {
    final l = context.appLocalizations;
    final settings = _value.copyWith(port: widget.saved.port);
    setState(() => _saving = true);
    final saved = await panelRun(() async {
      await ref
          .read(panelDeskProvider.notifier)
          .updateFail2ban(widget.serverId, settings);
    });
    if (saved && mounted) {
      await ref
          .read(panelFail2banProvider(widget.serverId).future)
          .then<void>((_) {}, onError: (Object _) {});
    }
    if (saved) {
      dialogs.showBanner(l.panelBanSaved, level: BannerLevel.success);
    }
    if (mounted) {
      setState(() => _saving = false);
      if (saved) {
        _undo();
      }
    }
    return saved;
  }

  Future<void> _addAddress() async {
    final l = context.appLocalizations;
    final entered = await dialogs.showCommonDialog<String>(
      child: InputDialog(
        title: l.panelBanAddAddress,
        value: '',
        hintText: '203.0.113.5',
        validator: (text) {
          final entry = text?.trim() ?? '';
          if (!isPanelBanAddress(entry)) {
            return l.panelBanAddressInvalid;
          }
          return panelBanAllows(_value.ignore, entry)
              ? l.panelBanAddressListed
              : null;
        },
      ),
    );
    if (entered != null && mounted) {
      _allow(entered.trim());
    }
  }

  void _allow(String entry) =>
      _edit(_value.copyWith(ignore: [..._value.ignore, entry]));

  Widget _reading(String text) => Text(
    text,
    style: AppTextStyle.headline
        .of(context, emphasized: true)
        .toTabular
        .copyWith(color: context.colorScheme.onSurface),
  );

  Widget _stops({
    required List<int> stops,
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    final all = panelBanStopsWith(stops, value);
    return Slider(
      value: all.indexOf(value).toDouble(),
      max: all.length - 1,
      divisions: all.length - 1,
      onChanged: _saving ? null : (index) => onChanged(all[index.round()]),
    );
  }

  Widget _tries() {
    final l = context.appLocalizations;
    final tries = _value.maxRetry;
    final fewest = tries < _fewestTries ? tries : _fewestTries;
    final most = tries > _mostTries ? tries : _mostTries;
    return PanelBlock(
      title: l.panelBanTries,
      trailing: _reading(l.panelBanTimes(tries)),
      child: Slider(
        value: tries.toDouble(),
        min: fewest.toDouble(),
        max: most.toDouble(),
        divisions: most - fewest,
        onChanged: _saving
            ? null
            : (value) => _edit(_value.copyWith(maxRetry: value.round())),
      ),
    );
  }

  Widget _length() {
    final l = context.appLocalizations;
    final time = _value.banTimeSec;
    final custom = _hasCustomTime;
    return PanelBlock(
      title: l.panelBanLength,
      trailing: _reading(
        time == panelBanForever ? l.panelBanForever : panelSpan(l, time),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in panelBanPresets)
                Chip(
                  label: preset == panelBanForever
                      ? l.panelBanForever
                      : panelSpan(l, preset),
                  selected: !custom && time == preset,
                  onPressed: _saving
                      ? null
                      : () {
                          _customTime = false;
                          _edit(_value.copyWith(banTimeSec: preset));
                        },
                ),
              Chip(
                label: l.custom,
                selected: custom,
                onPressed: _saving
                    ? null
                    : () {
                        _customTime = true;
                        _edit(
                          time == panelBanForever
                              ? _value.copyWith(banTimeSec: panelBanCustomStart)
                              : _value,
                        );
                      },
              ),
            ],
          ),
          if (custom) ...[
            const SizedBox(height: 14),
            _stops(
              stops: panelBanTimeStops,
              value: time,
              onChanged: (value) => _edit(_value.copyWith(banTimeSec: value)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _allowed(String? mine) {
    final l = context.appLocalizations;
    final ignore = _value.ignore;
    final full = ignore.length >= panelBanMaxAllowed;
    return generateSection(
      title: l.panelBanAllowed,
      atTop: true,
      last: true,
      footer: full ? l.panelBanAllowedFull(panelBanMaxAllowed) : null,
      items: [
        for (final entry in ignore)
          DecorationListItem(
            key: ValueKey(entry),
            leading: GlyphIcon(
              AppGlyphs.verified,
              size: 22,
              color: context.colorScheme.success,
            ),
            title: Text(entry),
            trailing: IconButton(
              tooltip: l.remove,
              onPressed: _saving
                  ? null
                  : () => _edit(
                      _value.copyWith(
                        ignore: [
                          for (final kept in ignore)
                            if (kept != entry) kept,
                        ],
                      ),
                    ),
              icon: const GlyphIcon(AppGlyphs.close, size: 18),
            ),
          ),
        if (!full && mine != null && !panelBanAllows(ignore, mine))
          _AddRow(
            glyph: AppGlyphs.locate,
            label: l.panelBanAddMine,
            detail: mine,
            onPressed: _saving ? null : () => _allow(mine),
          ),
        if (!full)
          _AddRow(
            glyph: AppGlyphs.add,
            label: l.panelBanAddAddress,
            onPressed: _saving ? null : () => unawaited(_addAddress()),
          ),
      ],
    );
  }

  Widget _saveBar() {
    final l = context.appLocalizations;
    final margin = context.listInsets.margin;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        margin,
        10,
        margin,
        12 + context.bottomInset,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        spacing: 10,
        children: [
          TonalButton(
            size: TonalButtonSize.compact,
            glyph: AppGlyphs.undo,
            label: l.undo,
            onPressed: _saving ? null : _undo,
          ),
          FilledButton.icon(
            // A press still fading cannot be disabled within the same button.
            key: ValueKey(_saving),
            onPressed: _saving ? null : () => unawaited(_save()),
            icon: _saving
                ? const ActivityIndicator(size: 18)
                : const GlyphIcon(AppGlyphs.check, fill: 1),
            label: Text(_saving ? l.panelBanSaving : l.save),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final mine = ref.watch(fingerprintExitInfoProvider)?.ip;
    final risksLockout =
        _value.banTimeSec == panelBanForever &&
        (mine == null || !panelBanAllows(_value.ignore, mine));
    return PopGuard(
      onPop: _changed || _saving ? (_) => _leave() : null,
      child: Column(
        children: [
          Expanded(
            child: PanelSoftwarePage(
              children: [
                ?widget.notice,
                _tries(),
                PanelBlock(
                  title: l.panelBanWindow,
                  trailing: _reading(panelSpan(l, _value.findTimeSec)),
                  child: _stops(
                    stops: panelBanWindowStops,
                    value: _value.findTimeSec,
                    onChanged: (value) =>
                        _edit(_value.copyWith(findTimeSec: value)),
                  ),
                ),
                _length(),
                if (risksLockout) PanelNotice(title: l.panelBanForeverTip),
                _allowed(mine),
              ],
            ),
          ),
          AnimatedSize(
            duration: context.motionDuration(commonDuration),
            curve: Easing.standard,
            alignment: Alignment.topCenter,
            child: _changed || _saving
                ? _saveBar()
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  const _AddRow({
    required this.glyph,
    required this.label,
    this.detail,
    required this.onPressed,
  });

  final Glyph glyph;
  final String label;
  final String? detail;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final color = context.colorScheme.primary;
    final detail = this.detail;
    return DecorationListItem(
      leading: GlyphIcon(glyph, size: 22, color: color),
      title: Text(label, style: TextStyle(color: color)),
      trailing: detail == null
          ? null
          : Text(detail, style: DashboardText.label(context)),
      onPressed: onPressed,
    );
  }
}

/// The settings where someone has changed the file by hand: the panel leaves
/// such a file alone.
class PanelBanSettingsView extends StatelessWidget {
  const PanelBanSettingsView({super.key, required this.settings});

  final PanelFail2banSettings settings;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final time = settings.banTimeSec;
    return PanelSoftwarePage(
      children: [
        PanelNotice(
          tone: PanelTone.neutral,
          title: l.panelBanLocked,
          message: l.panelBanLockedTip,
        ),
        generateGroup([
          for (final (label, reading) in [
            (l.panelBanTries, l.panelBanTimes(settings.maxRetry)),
            (l.panelBanWindow, panelSpan(l, settings.findTimeSec)),
            (
              l.panelBanLength,
              time == panelBanForever ? l.panelBanForever : panelSpan(l, time),
            ),
          ])
            DecorationListItem(title: Text(label), trailing: Text(reading)),
        ]),
        if (settings.ignore.isNotEmpty)
          generateSection(
            title: l.panelBanAllowed,
            atTop: true,
            last: true,
            items: [
              for (final entry in settings.ignore)
                DecorationListItem(
                  leading: GlyphIcon(
                    AppGlyphs.verified,
                    size: 22,
                    color: context.colorScheme.success,
                  ),
                  title: Text(entry),
                ),
            ],
          ),
      ],
    );
  }
}
