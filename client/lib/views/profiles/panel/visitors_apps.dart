import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

const _clientsGuideUrl = 'https://fand.dev/go/mintyx-clients';

String panelShareFormatLabel(
  AppLocalizations appLocalizations,
  String format,
) => switch (format) {
  'links' => appLocalizations.panelVisitorFormatLinks,
  'mihomo' => 'Clash Meta / mihomo',
  'myntra' => appLocalizations.panelVisitorFormatMyntra,
  _ => format,
};

enum PanelDeviceOs { ios, android, windows, macos }

/// The device this app runs on, or an iPhone where the panel advises on
/// none of its kind.
PanelDeviceOs panelDeviceOsOf({
  required bool isAndroid,
  required bool isWindows,
  required bool isMacOS,
}) => isAndroid
    ? PanelDeviceOs.android
    : isWindows
    ? PanelDeviceOs.windows
    : isMacOS
    ? PanelDeviceOs.macos
    : PanelDeviceOs.ios;

/// Each app's name and the subscription format it imports; only apps whose
/// core dials every kind of line a panel makes.
List<(String, String)> _appsFor(PanelDeviceOs os) => switch (os) {
  PanelDeviceOs.ios => const [
    ('Shadowrocket', 'links'),
    ('Streisand', 'links'),
  ],
  PanelDeviceOs.android => const [('v2rayNG', 'links'), ('FlClash', 'mihomo')],
  PanelDeviceOs.windows || PanelDeviceOs.macos => const [
    ('v2rayN', 'links'),
    ('Clash Verge Rev', 'mihomo'),
  ],
};

/// Which app the person a visitor is shared with installs, by their device.
class PanelVisitorClientApps extends StatefulWidget {
  const PanelVisitorClientApps({super.key, required this.initialOs});

  final PanelDeviceOs initialOs;

  @override
  State<PanelVisitorClientApps> createState() => _PanelVisitorClientAppsState();
}

class _PanelVisitorClientAppsState extends State<PanelVisitorClientApps> {
  late var _os = widget.initialOs;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return generateSection(
      title: appLocalizations.panelVisitorAppsTitle,
      footer: appLocalizations.panelVisitorAppsHint,
      items: [
        DecorationListItem(
          title: SegmentedControl<PanelDeviceOs>(
            size: TonalButtonSize.section,
            stretches: true,
            segments: [
              (PanelDeviceOs.ios, 'iPhone / iPad'),
              (PanelDeviceOs.android, appLocalizations.panelVisitorAppsAndroid),
              (PanelDeviceOs.windows, 'Windows'),
              (PanelDeviceOs.macos, 'Mac'),
            ],
            value: _os,
            onChanged: (os) => setState(() => _os = os),
          ),
        ),
        for (final (name, format) in _appsFor(_os))
          DecorationListItem(
            title: Text(name),
            subtitle: Text(
              appLocalizations.panelVisitorAppsUse(
                panelShareFormatLabel(appLocalizations, format),
              ),
            ),
          ),
        DecorationListItem(
          title: Text(
            appLocalizations.panelVisitorAppsGuide,
            style: TextStyle(color: context.colorScheme.primary),
          ),
          trailing: const GlyphIcon(AppGlyphs.openExternal),
          onPressed: () => unawaited(launchUrl(Uri.parse(_clientsGuideUrl))),
        ),
      ],
    );
  }
}
