import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/pages/scan.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/add_server.dart';
import 'package:fl_clash/views/profiles/add_panel_server.dart';
import 'package:fl_clash/views/profiles/custom/custom.dart';
import 'package:fl_clash/views/profiles/deploy_panel_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> scanServerCode(BuildContext context, WidgetRef ref) async {
  final profilesAction = ref.read(profilesActionProvider.notifier);
  if (system.isDesktop) {
    unawaited(profilesAction.addProfileFormQrCode());
    return;
  }
  final url = await BaseNavigator.push(context, const ScanPage());
  if (url == null) {
    return;
  }
  if (context.mounted) {
    await whenRouteUncovered(context);
  }
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(profilesAction.addProfileFromLink(url));
  });
}

/// The ways to add a server, in a menu out of the control [builder] makes.
class AddProfileMenu extends ConsumerWidget {
  const AddProfileMenu({
    super.key,
    this.onlyMore = false,
    required this.builder,
  });

  /// Leaves out what the first page already offers by itself.
  final bool onlyMore;
  final Widget Function(PopupOpen open) builder;

  Future<void> _handleAddProfileFormFile(WidgetRef ref) async {
    unawaited(ref.read(profilesActionProvider.notifier).addProfileFormFile());
  }

  Future<void> _toSendFromPhone(WidgetRef ref) async {
    final profilesAction = ref.read(profilesActionProvider.notifier);
    if (!(await app?.requestLocalNetworkPermission() ?? true)) {
      final appLocalizations = currentAppLocalizations;
      final res = await dialogs.showMessage(
        message: TextSpan(text: appLocalizations.sendFromPhonePermissionDenied),
        confirmText: appLocalizations.settings,
      );
      if (res == true) {
        await app?.openAppSettings();
      }
      return;
    }
    final link = await dialogs.showCommonDialog<String>(
      child: const _SendFromPhoneDialog(),
    );
    if (link == null) {
      return;
    }
    final appLocalizations = currentAppLocalizations;
    final confirmed = await dialogs.showMessage(
      title: appLocalizations.sendFromPhoneConfirmTitle,
      message: TextSpan(text: link),
      confirmText: appLocalizations.import,
    );
    if (confirmed == true) {
      unawaited(profilesAction.addProfileFromLink(link));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final concord = ref.watch(coreHandlerProvider).isConcord;
    final canDeploy = ref.watch(secretStoreProvider) != null;
    final qrUnsupported = concord && (system.isWindows || system.isLinux);
    final scan = PopupMenuItem(
      glyph: AppGlyphs.qrCode,
      label: system.isDesktop
          ? appLocalizations.addServerScanImage
          : appLocalizations.addServerScan,
      subtitle: qrUnsupported ? appLocalizations.serviceUnavailable : null,
      onPressed: qrUnsupported ? null : () => scanServerCode(context, ref),
    );
    final more = [
      PopupMenuItem(
        glyph: AppGlyphs.importFile,
        label: appLocalizations.addServerFile,
        onPressed: () => _handleAddProfileFormFile(ref),
      ),
      if (concord)
        PopupMenuItem(
          glyph: AppGlyphs.edit,
          label: appLocalizations.addServerManual,
          onPressed: () {
            final id = ref
                .read(profilesActionProvider.notifier)
                .addCustomProfile(appLocalizations.customProfile);
            BaseNavigator.push(
              context,
              CustomProfileView(profileId: id, isNew: true),
            );
          },
        ),
      if (canDeploy)
        PopupMenuItem(
          glyph: AppGlyphs.key,
          label: appLocalizations.addServerPanel,
          onPressed: () => showAddPanelServerSheet(context),
        ),
      if (system.isTV)
        PopupMenuItem(
          glyph: AppGlyphs.devices,
          label: appLocalizations.sendFromPhone,
          onPressed: () => _toSendFromPhone(ref),
        ),
    ];
    return PopupAnchor(
      targetBuilder: builder,
      popupBuilder: (_) => PopupMenu(
        items: onlyMore
            ? [if (canDeploy || system.isDesktop) scan, ...more]
            : [
                PopupMenuItem(
                  glyph: AppGlyphs.link,
                  label: appLocalizations.addServerPaste,
                  subtitle: appLocalizations.addServerPasteHint,
                  onPressed: () => showAddServerSheet(context),
                ),
                scan,
                if (canDeploy)
                  PopupMenuItem(
                    glyph: AppGlyphs.sparkle,
                    label: appLocalizations.addServerOwn,
                    subtitle: appLocalizations.addServerOwnHint,
                    onPressed: () => showDeployPanelServerSheet(context),
                  ),
                PopupMenuItem(
                  glyph: AppGlyphs.moreCircle,
                  label: appLocalizations.addServerMore,
                  subItems: more,
                ),
              ],
      ),
    );
  }
}

class _SendFromPhoneDialog extends StatefulWidget {
  const _SendFromPhoneDialog();

  @override
  State<_SendFromPhoneDialog> createState() => _SendFromPhoneDialogState();
}

class _SendFromPhoneDialogState extends State<_SendFromPhoneDialog> {
  LinkReceiver? _receiver;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final appLocalizations = currentAppLocalizations;
    final receiver = await LinkReceiver.start((
      title: appLocalizations.sendFromPhonePageTitle,
      hint: appLocalizations.sendFromPhonePageHint,
      send: appLocalizations.send,
      sent: appLocalizations.sendFromPhonePageSent,
      invalid: appLocalizations.invalidLinkTip,
    )).catchError((Object _) => null);
    if (!mounted) {
      unawaited(receiver?.close());
      return;
    }
    setState(() {
      _receiver = receiver;
      _failed = receiver == null;
    });
    final link = await receiver?.link;
    if (link != null && mounted) {
      Navigator.of(context).pop(link);
    }
  }

  @override
  void dispose() {
    unawaited(_receiver?.close());
    super.dispose();
  }

  Widget _buildContent(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    if (_failed) {
      return Text(
        appLocalizations.sendFromPhoneNoNetwork,
        textAlign: TextAlign.center,
      );
    }
    final address = _receiver?.address.toString();
    if (address == null) {
      return const SizedBox.square(
        dimension: 96,
        child: Center(child: ActivityIndicator()),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        QrCodeView(data: address, size: 200),
        SelectableText(address, textAlign: TextAlign.center),
        Text(appLocalizations.sendFromPhoneTip, textAlign: TextAlign.center),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: context.appLocalizations.sendFromPhone,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.appLocalizations.cancel),
        ),
      ],
      child: _buildContent(context),
    );
  }
}
