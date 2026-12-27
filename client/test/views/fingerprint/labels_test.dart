import 'dart:io';

import 'package:fl_clash/common/fingerprint_marks.dart';
import 'package:fl_clash/common/fingerprint_report.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/views/fingerprint/labels.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a node is taken at its name for the country it leaves from', () {
    for (final (name, code, says) in [
      ('🇯🇵 01', 'JP', true),
      ('japan-02', 'JP', true),
      ('日本 03', 'JP', true),
      ('🇯🇵 01', 'KR', false),
      ('Backbone', 'JP', false),
    ]) {
      expect(namesCountry(name, code), says, reason: '$name $code');
    }
  });

  test('a language the match button cannot reach says where to change it', () {
    final l = lookupAppLocalizations(const Locale('en'));
    final wording = FingerprintWording(l, hideAddresses: false);
    String? tipOf(
      FingerprintCheck check, {
      CheckVerdict fit = CheckVerdict.good,
      Set<FingerprintMark> marks = const {},
    }) => wording.tipOf(
      FingerprintItem(check: check, fit: fit, value: 'en-US', marks: marks),
    );

    expect(
      tipOf(FingerprintCheck.browserLanguage, fit: CheckVerdict.notice),
      contains(l.fingerprintBrowserLanguageTip),
    );
    expect(tipOf(FingerprintCheck.browserLanguage), isNull);
    expect(
      tipOf(FingerprintCheck.language, marks: const {FingerprintMark.china}),
      l.fingerprintChineseLanguageTip,
    );
  });

  test('every persona has a portrait', () {
    for (final persona in FingerprintPersona.values) {
      expect(File(persona.portrait).existsSync(), isTrue, reason: persona.name);
    }
  });

  test('formats all network and security checks and masks usernames', () {
    final l = lookupAppLocalizations(const Locale('en'));
    final visible = FingerprintWording(l, hideAddresses: false);
    final hidden = FingerprintWording(l, hideAddresses: true);

    for (final group in FingerprintGroup.values) {
      expect(group.label(l), isNotEmpty);
    }
    for (final check in FingerprintCheck.values) {
      expect(check.label(l), isNotEmpty);
      expect(check.glyph, isNotNull);
    }

    const ntpItem = FingerprintItem(
      check: FingerprintCheck.ntp,
      fit: CheckVerdict.notice,
      value: 'ntp.aliyun.com\nskew:75',
      marks: {FingerprintMark.china},
    );
    expect(
      visible.valueOf(ntpItem),
      'ntp.aliyun.com\n${l.fingerprintClockSkew(75)}',
    );
    expect(visible.faceOf(ntpItem).text, 'ntp.aliyun.com');
    expect(visible.tipOf(ntpItem), contains(l.fingerprintNtpOffTip));
    expect(visible.tipOf(ntpItem), contains(l.fingerprintNtpChinaTip));

    const secItem = FingerprintItem(
      check: FingerprintCheck.windowsSecurity,
      fit: CheckVerdict.risk,
      value: 'test_signing\ndefender_sig_stale:21',
    );
    expect(
      visible.valueOf(secItem),
      '${l.fingerprintTestSigning}\n${l.fingerprintDefenderSigStale(21)}',
    );
    expect(visible.faceOf(secItem).text, l.fingerprintTestSigning);

    const accountItem = FingerprintItem(
      check: FingerprintCheck.accountSession,
      fit: CheckVerdict.notice,
      value: 'builtin_admin\nuser:张三',
      marks: {FingerprintMark.china},
    );
    expect(visible.valueOf(accountItem), contains('张三'));
    expect(hidden.valueOf(accountItem), isNot(contains('张三')));
    expect(hidden.valueOf(accountItem), contains('*****'));
    expect(visible.tipOf(accountItem), l.fingerprintAccountSessionTip);

    const cleanHardware = FingerprintItem(
      check: FingerprintCheck.hardwareProfile,
      fit: CheckVerdict.good,
      value: 'uptime:12\npower:battery',
    );
    expect(visible.faceOf(cleanHardware).text, l.fingerprintClean);
    expect(
      visible.valueOf(cleanHardware),
      '${l.fingerprintUptimeHours(12)}\n${l.fingerprintPowerBattery}',
    );
  });
}
