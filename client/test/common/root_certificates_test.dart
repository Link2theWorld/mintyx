import 'package:fl_clash/common/root_certificates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RootCertificate root(String name, {String? country, String? organization}) =>
      RootCertificate(
        id: '1',
        name: name,
        isForWeb: true,
        isShared: false,
        organization: organization,
        countryCode: country,
      );

  test('reads whose it is, and skips what is no certificate', () {
    final roots = rootCertificatesOf([
      {
        'id': 'A',
        'name': 'campus',
        'web': false,
        'shared': true,
        'organization': ' School ',
        'country': 'KR',
        'until': '2036-10-23',
      },
      {
        'id': 'B',
        'name': 'bare',
        'web': true,
        'shared': false,
        'organization': '',
        'country': null,
        'until': 'never',
      },
      {'id': 'C'},
      'D',
    ])!;

    expect(roots, [
      RootCertificate(
        id: 'A',
        name: 'campus',
        isForWeb: false,
        isShared: true,
        organization: 'School',
        countryCode: 'KR',
        until: DateTime(2036, 10, 23),
      ),
      const RootCertificate(
        id: 'B',
        name: 'bare',
        isForWeb: true,
        isShared: false,
      ),
    ]);
    expect(rootCertificatesOf(null), isNull);
  });

  test('the country is the one written, or the one of its domain', () {
    expect(root('SecuU CA', country: 'kr').home, 'KR');
    expect(root('wifissl.korea.ac.kr').home, 'KR');
    expect(root('*.example.co.uk').home, 'GB');
    expect(root('gateway').home, isNull);
    expect(root('wifi.example.com').home, isNull);
    expect(root('app.example.io').home, isNull);
    expect(root('Root CA v1.de').home, isNull);
    expect(root('Some CA', country: 'EN').home, isNull);
  });

  test('a blank left by openssl does not point to Australia', () {
    final blank = root(
      'proxy',
      country: 'AU',
      organization: 'Internet Widgits Pty Ltd',
    );
    expect(blank.home, isNull);
    expect(root('proxy', country: 'AU', organization: 'Acme').home, 'AU');
  });

  test('a program used everywhere is named and tells no country', () {
    expect(
      {
        for (final name in [
          'AdGuard Personal CA',
          'Charles Proxy CA (1 Jan 2026, computer)',
          'mkcert person@computer',
          'ESET SSL Filter CA',
          'Zscaler Root CA',
          'campus-wifi',
        ])
          name.split(' ').first: root(name, country: 'US').maker,
      },
      {
        'AdGuard': RootMaker.adBlocker,
        'Charles': RootMaker.developer,
        'mkcert': RootMaker.developer,
        'ESET': RootMaker.antivirus,
        'Zscaler': RootMaker.workplace,
        'campus-wifi': null,
      },
    );
    expect(root('Zscaler Root CA', country: 'US').home, isNull);
    // Sold to Chinese workplaces above all, so its country does tell.
    expect(root('SANGFOR SSL CA', country: 'CN').home, 'CN');
    expect(root('City of Palo Alto', country: 'US').home, 'US');
  });

  test('only one that vouches for sites is that of the channel', () {
    expect(isAcademicChannelRoot(root('Scholar Root CA v1')), isTrue);
    expect(isAcademicChannelRoot(root('Scholar Service V2')), isTrue);
    expect(isAcademicChannelRoot(root('Scholarly Root')), isFalse);
    expect(isAcademicChannelBrowser('Open 浏览器'), isTrue);
    expect(isAcademicChannelBrowser('Opera'), isFalse);
  });
}
