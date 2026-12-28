import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/mintyx.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/secret_store.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;

class PanelBackdrop extends StatelessWidget {
  const PanelBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (PanelInWindow.of(context)) {
      return child;
    }
    return Stack(
      children: [
        const Positioned.fill(child: SkyBackdrop()),
        child,
      ],
    );
  }
}

/// Marks a panel page shown in a window of the desktop, which lays its own
/// surface under the page in place of the sky.
class PanelInWindow extends InheritedWidget {
  const PanelInWindow({super.key, required this.isFront, required super.child});

  final bool Function() isFront;

  static bool of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PanelInWindow>() != null;

  /// Whether no other window has come forward; a page in none is in front.
  static bool isFrontOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PanelInWindow>()?.isFront() ?? true;

  @override
  bool updateShouldNotify(PanelInWindow oldWidget) => false;
}

/// A form is of the paper that lies on the sky; in a window it is of what the
/// window is made of.
SheetProps panelSheetProps(BuildContext context) => SheetProps(
  backgroundColor: PanelInWindow.of(context)
      ? null
      : SkyColors.of(context).paper,
);

class PanelAsyncBody<T> extends StatelessWidget {
  const PanelAsyncBody({
    super.key,
    required this.value,
    required this.onRetry,
    required this.builder,
  });

  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final error = value.hasValue ? null : value.error;
    return NullStatusSwitcher(
      isLoading: value.isLoading && !value.hasValue,
      isEmpty: error != null && !value.isLoading,
      nullStatus: NullStatus(
        illustration: NullStatusIllustration.error,
        label: appLocalizations.panelLoadFailed,
        description: error == null ? null : panelErrorMessage(error),
        action: TonalButton(
          size: TonalButtonSize.bar,
          glyph: AppGlyphs.refresh,
          label: appLocalizations.retry,
          onPressed: onRetry,
        ),
      ),
      child: value.hasValue ? builder(value.requireValue) : const SizedBox(),
    );
  }
}

String panelErrorMessage(Object error) =>
    userFacingErrorMessage(error, currentAppLocalizations);

String panelProtocolLabel(String protocol, AppLocalizations appLocalizations) =>
    switch (protocol) {
      PanelProtocols.reality => 'VLESS + REALITY',
      PanelProtocols.xhttp => 'VLESS + XHTTP',
      PanelProtocols.hysteria2 => 'Hysteria2',
      PanelProtocols.naive => 'NaiveProxy',
      PanelProtocols.forward => appLocalizations.panelLineForward,
      PanelProtocols.shadowsocks => 'Shadowsocks',
      _ => protocol,
    };

String panelExitProtocolLabel(String protocol, AppLocalizations l) =>
    switch (protocol) {
      'freedom' => l.panelExitKindFreedom,
      'wireguard' => 'WireGuard',
      'shadowsocks' => 'Shadowsocks',
      'vmess' => 'VMess',
      'trojan' => 'Trojan',
      'hysteria' || 'hysteria2' => 'Hysteria2',
      _ => protocol.toUpperCase(),
    };

/// Why a line's `matchRtt` does nothing here, or not for every website.
String? panelLineRttTrouble(AppLocalizations l, PanelEngine? engine) {
  final rtt = engine?.rtt;
  if (rtt == null) {
    return null;
  }
  if (!rtt.xray) {
    return l.panelRttNoXray;
  }
  return switch (rtt.problem) {
    '' => null,
    'unsupported' => l.panelRttUnsupported,
    'interface' => l.panelRttInterface,
    'conflict' => l.panelRttConflict,
    _ => l.panelRttRefused,
  };
}

String? panelExitRttTrouble(AppLocalizations l, PanelEngine? engine) {
  final rtt = engine?.rtt;
  if (engine == null || rtt == null) {
    return null;
  }
  if (!rtt.xray) {
    return l.panelRttNoXray;
  }
  return engine.canServeNaive && !rtt.caddy ? l.panelRttNoCaddy : null;
}

/// The request field a refused save names, such as `port`; "" for none.
String panelErrorField(Object? error) =>
    error is PanelException ? error.field : '';

String panelRegionLabel(AppLocalizations l, String region) => switch (region) {
  '' => l.panelRegionAuto,
  'jp' => l.panelRegionJp,
  'kr' => l.panelRegionKr,
  'hk' => l.panelRegionHk,
  'tw' => l.panelRegionTw,
  'sg' => l.panelRegionSg,
  'us' => l.panelRegionUs,
  'eu' => l.panelRegionEu,
  'other' => l.panelRegionOther,
  _ => region,
};

void showPanelNotApplied(PanelException error) {
  dialogs.showBanner(
    userFacingErrorMessage(error, currentAppLocalizations),
    level: BannerLevel.warning,
  );
}

/// Runs a change from a form: null once the panel saved it, else the error
/// for the form to show. Saved but not applied counts as saved.
Future<Object?> panelFormChange(Future<void> Function() change) async {
  try {
    await change();
    return null;
  } on PanelException catch (error) {
    if (error.isNotApplied) {
      showPanelNotApplied(error);
      return null;
    }
    return error;
  } catch (error) {
    return error;
  }
}

/// True once the panel saved [change]; a failure shows as a banner.
Future<bool> panelRun(Future<void> Function() change) async {
  final saved = await globalState.safeRun(() async {
    try {
      await change();
    } on PanelException catch (error) {
      if (!error.isNotApplied) {
        rethrow;
      }
      showPanelNotApplied(error);
    }
    return true;
  });
  return saved ?? false;
}

/// Under how to pair a server again: the deployer and [retry], then the
/// [command] an SSH server can also be paired again with from a terminal.
class PanelRepairActions extends StatelessWidget {
  const PanelRepairActions({
    super.key,
    required this.command,
    required this.retry,
  });

  final String? command;
  final Widget retry;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final command = this.command;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 24,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (command != null)
              TonalButton(
                size: TonalButtonSize.bar,
                glyph: AppGlyphs.openExternal,
                label: appLocalizations.mintyxGetDeployer,
                onPressed: () =>
                    openMintyxQuickStart(appLocalizations.localeName),
              ),
            retry,
          ],
        ),
        if (command != null)
          Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Text(
                appLocalizations.panelRepairTerminal,
                textAlign: TextAlign.center,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
              SelectableText(command, textAlign: TextAlign.center),
              TonalButton(
                size: TonalButtonSize.bar,
                glyph: AppGlyphs.copy,
                label: appLocalizations.copy,
                onPressed: () => dialogs.copy(command),
              ),
            ],
          ),
      ],
    );
  }
}

Widget panelSectionNote(BuildContext context, {Object? error}) {
  return DecorationListItem(
    title: error == null
        ? const Align(
            alignment: AlignmentDirectional.centerStart,
            child: ActivityIndicator(size: 20),
          )
        : Text(
            panelErrorMessage(error),
            style: AppTextStyle.body.of(context).toLight,
          ),
  );
}

Widget panelSectionWarning(BuildContext context, String text) {
  final warning = context.colorScheme.warning;
  return DecorationListItem(
    leading: GlyphIcon(AppGlyphs.warning, color: warning),
    title: Text(text, style: TextStyle(color: warning)),
  );
}

/// Reloads a panel's visitors every 30 seconds while [child] is in view.
class PanelVisitorsPolling extends ConsumerStatefulWidget {
  const PanelVisitorsPolling({
    super.key,
    required this.serverId,
    required this.child,
  });

  final String serverId;
  final Widget child;

  @override
  ConsumerState<PanelVisitorsPolling> createState() =>
      _PanelVisitorsPollingState();
}

class _PanelVisitorsPollingState extends ConsumerState<PanelVisitorsPolling>
    with WidgetsBindingObserver, ActivePollingMixin<PanelVisitorsPolling> {
  @override
  Duration get pollInterval => const Duration(seconds: 30);

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) {
    final provider = panelVisitorsProvider(widget.serverId);
    final visitors = ref.read(provider);
    if (!visitors.hasValue || visitors.isLoading) {
      return Future.value();
    }
    return ref.refresh(provider.future);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Asks a panel again for [answers], opening it anew if that failed. A panel
/// the credential store would not open is opened anew only [byUser]: reading
/// it again can raise the system's prompt. An answer still on its way, or
/// one nobody shows, is left alone.
void panelAskAgain(
  WidgetRef ref,
  String serverId,
  List<ProviderBase<AsyncValue<Object?>>> answers, {
  bool byUser = false,
}) {
  final api = panelApiProvider(serverId);
  if (ref.exists(api)) {
    final opened = ref.read(api);
    if (opened.hasError && (byUser || opened.error is! SecretStoreException)) {
      ref.invalidate(api);
    }
  }
  for (final answer in answers) {
    if (ref.exists(answer) && !ref.read(answer).isLoading) {
      ref.invalidate(answer);
    }
  }
}

/// One of several pages stacked in one place, kept as it was while another
/// shows.
class PanelTabSlot extends StatelessWidget {
  const PanelTabSlot({
    super.key,
    required this.active,
    required this.pageActive,
    this.opacity = kAlwaysCompleteAnimation,
    required this.child,
  });

  final bool active;

  /// Whether the page around it shows, which a slot can only narrow.
  final bool pageActive;
  final Animation<double> opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: !active,
      child: PageActivityScope(
        isActive: active && pageActive,
        child: TickerMode(
          enabled: active,
          child: ExcludeFocus(
            excluding: !active,
            child: FadeTransition(opacity: opacity, child: child),
          ),
        ),
      ),
    );
  }
}
