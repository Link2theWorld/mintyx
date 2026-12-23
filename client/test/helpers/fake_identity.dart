import 'package:fl_clash/common/root_certificates.dart';
import 'package:fl_clash/common/system_identity.dart';

const Browser chrome = (id: 'com.google.Chrome', name: 'Chrome');
const Browser safari = (id: 'com.apple.Safari', name: 'Safari');

const americanMac = SystemIdentity(
  timeZone: 'America/Los_Angeles',
  languages: ['en-US'],
  region: 'en-US',
  browsers: [chrome, safari],
  browserId: 'com.google.Chrome',
);

/// Holds the settings a test changes, and notes each change it is asked for.
class FakeIdentityHost implements SystemIdentityHost {
  FakeIdentityHost([this.identity = americanMac]);

  SystemIdentity identity;
  SystemChange answer = SystemChange.done;
  Exception? failure;
  var reads = 0;
  final changes = <String>[];
  List<String>? apps = const [];
  Exception? appsFailure;

  @override
  Future<SystemIdentity> read() async {
    reads++;
    return identity;
  }

  @override
  Future<SystemChange> setTimeZone(String zone, {required String prompt}) =>
      _change('time zone $zone', timeZone: zone);

  @override
  Future<SystemChange> setLanguage(String tag) =>
      _change('language $tag', language: tag);

  @override
  Future<SystemChange> setBrowser(Browser browser) =>
      _change('browser ${browser.name}', browser: browser);

  @override
  bool isComputerName(String name) => name.isNotEmpty && !name.contains("'");

  @override
  Future<String> plainComputerName() async => 'MacBook Pro';

  @override
  Future<SystemChange> setComputerName(String name, {required String prompt}) =>
      _change('computer name $name', computerName: name);

  @override
  Future<SystemChange> turnOffPersonalizedAds() =>
      _change('ads off', hasPersonalizedAds: false);

  @override
  Future<List<RootCertificate>?> rootCertificates() async =>
      identity.rootCertificates;

  @override
  Future<SystemChange> removeRootCertificate(
    RootCertificate root, {
    required String prompt,
  }) => _change('root ${root.name}', removed: root);

  @override
  bool locksLocationApps = true;

  @override
  Future<List<String>?> locationApps({required String prompt}) async {
    if (appsFailure case final failure?) throw failure;
    return apps;
  }

  @override
  Future<void> openLocationSettings() async => changes.add('settings');

  Future<SystemChange> _change(
    String note, {
    String? timeZone,
    String? language,
    Browser? browser,
    String? computerName,
    bool? hasPersonalizedAds,
    RootCertificate? removed,
  }) async {
    changes.add(note);
    if (failure case final failure?) throw failure;
    if (answer == SystemChange.done) {
      identity = SystemIdentity(
        timeZone: timeZone ?? identity.timeZone,
        automaticTimeZone: identity.automaticTimeZone,
        languages: language == null ? identity.languages : [language],
        region: language ?? identity.region,
        browsers: identity.browsers,
        browserId: browser?.id ?? identity.browserId,
        salesCountry: identity.salesCountry,
        isLocationOn: identity.isLocationOn,
        computerName: computerName ?? identity.computerName,
        ownerNames: identity.ownerNames,
        inputMethods: identity.inputMethods,
        hasPersonalizedAds: hasPersonalizedAds ?? identity.hasPersonalizedAds,
        rootCertificates: identity.rootCertificates
            ?.where((root) => root != removed)
            .toList(),
      );
    }
    return answer;
  }
}
