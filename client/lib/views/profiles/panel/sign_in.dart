import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/login_key.dart';
import 'package:fl_clash/common/panel.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_sign_in.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _busyIndicator = RepaintBoundary(child: ActivityIndicator(size: 20));

/// The three levels of signing in to a panel, chosen per server: the pairing
/// token, a key pair, and a key pair whose changes need Touch ID.
class PanelSignInSection extends ConsumerStatefulWidget {
  const PanelSignInSection({super.key, required this.server});

  final PanelServer server;

  @override
  ConsumerState<PanelSignInSection> createState() => _PanelSignInSectionState();
}

class _PanelSignInSectionState extends ConsumerState<PanelSignInSection> {
  PanelSignInMode? _changing;

  Future<void> _set(PanelSignInMode mode) async {
    if (_changing != null) {
      return;
    }
    setState(() => _changing = mode);
    final result = await globalState.safeRun(() async {
      try {
        return await ref
            .read(panelSignInActionsProvider.notifier)
            .setMode(
              widget.server,
              mode,
              password: () => dialogs.showPasswordInput(
                title: currentAppLocalizations.panelAccountConfirmPassword,
                allowEmpty: false,
              ),
            );
      } on LoginKeyCancelledException {
        return PanelSignInSwitch.unchanged;
      }
    });
    if (!mounted) {
      return;
    }
    setState(() => _changing = null);
    final appLocalizations = currentAppLocalizations;
    switch (result) {
      case PanelSignInSwitch.switched:
        dialogs.showBanner(
          appLocalizations.panelSignInChanged,
          level: BannerLevel.success,
        );
      case PanelSignInSwitch.oldKeysLeft:
        dialogs.showBanner(
          appLocalizations.panelSignInOldKeysLeft,
          level: BannerLevel.warning,
        );
      case PanelSignInSwitch.unchanged || null:
    }
  }

  Widget _leading(bool selected) => SizedBox.square(
    dimension: 24,
    child: selected ? const Center(child: SelectionCheck()) : null,
  );

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final mode = ref.watch(panelSignInProvider(widget.server.id)).value?.mode;
    if (mode == null) {
      return const SizedBox.shrink();
    }
    final hardwareAvailable =
        ref.watch(loginHardwareAvailableProvider).value ?? false;
    final keyMode = mode != PanelSignInMode.password;
    final idle = _changing == null;
    final footer = [
      switch (mode) {
        PanelSignInMode.password => appLocalizations.panelSignInPasswordFooter,
        PanelSignInMode.key => appLocalizations.panelSignInKeyFooter,
        PanelSignInMode.hardware => appLocalizations.panelSignInHardwareFooter,
      },
      if (keyMode && !hardwareAvailable) appLocalizations.panelSignInNoHardware,
    ].join('\n');
    final switchingHardware =
        _changing == PanelSignInMode.hardware ||
        (_changing == PanelSignInMode.key && mode == PanelSignInMode.hardware);
    return generateSection(
      title: appLocalizations.panelSignInMode,
      footer: footer,
      items: [
        DecorationListItem(
          isSelected: mode == PanelSignInMode.password,
          leading: _leading(mode == PanelSignInMode.password),
          title: Text(appLocalizations.panelSignInPassword),
          subtitle: Text(appLocalizations.panelSignInPasswordNote),
          trailing: _changing == PanelSignInMode.password
              ? _busyIndicator
              : null,
          onPressed: keyMode && idle
              ? () => _set(PanelSignInMode.password)
              : null,
        ),
        DecorationListItem(
          isSelected: keyMode,
          leading: _leading(keyMode),
          title: Text(appLocalizations.panelSignInKey),
          subtitle: Text(appLocalizations.panelSignInKeyNote),
          trailing: _changing == PanelSignInMode.key && !keyMode
              ? _busyIndicator
              : null,
          onPressed: !keyMode && idle ? () => _set(PanelSignInMode.key) : null,
        ),
        if (keyMode)
          DecorationListItem(
            leading: const SizedBox.square(
              dimension: 24,
              child: Center(child: GlyphIcon(AppGlyphs.lock)),
            ),
            title: Text(appLocalizations.panelSignInHardware),
            subtitle: Text(appLocalizations.panelSignInHardwareNote),
            trailing: switchingHardware
                ? _busyIndicator
                : Switch(
                    value: mode == PanelSignInMode.hardware,
                    onChanged: hardwareAvailable && idle
                        ? (on) => _set(
                            on ? PanelSignInMode.hardware : PanelSignInMode.key,
                          )
                        : null,
                  ),
          ),
      ],
    );
  }
}
