import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/exits_form.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the exit domain strategy help names the IPv4-only setting by the '
      'label the settings page shows', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      expect(
        l.panelExitFreedomDomainStrategyHelp,
        contains(l.panelSettingsIpv4Only),
        reason: '$locale',
      );
    }
  });

  test('the origins note counts a single source in the singular', () {
    String note(String language, int done) => lookupAppLocalizations(
      Locale(language),
    ).panelAttackOriginsNote(done, 2);

    expect(note('en', 1), startsWith('1 source looked up, 2 waiting.'));
    expect(note('en', 3), startsWith('3 sources looked up, 2 waiting.'));
    expect(note('fr', 0), startsWith('0 source recherchée, 2 en attente.'));
    expect(note('fr', 1), startsWith('1 source recherchée,'));
    expect(note('fr', 2), startsWith('2 sources recherchées,'));
    expect(note('es', 1), startsWith('1 fuente consultada, 2 en espera.'));
    expect(note('es', 4), startsWith('4 fuentes consultadas,'));
  });

  test('lines, exits and settings name a region alike', () {
    final l = lookupAppLocalizations(const Locale('en'));

    expect(panelRegionLabel(l, ''), l.panelRegionAuto);
    expect(panelRegionLabel(l, 'kr'), l.panelRegionKr);
    expect(panelRegionLabel(l, 'mars'), 'mars');
    expect(panelExitRegionLabel(l, ''), l.panelExitRegionNone);
    expect(panelExitRegionLabel(l, 'kr'), l.panelRegionKr);
  });
}
