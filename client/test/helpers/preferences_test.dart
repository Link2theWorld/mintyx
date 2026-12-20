import 'package:fl_clash/common/preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferencesStorePlatform found;

  test('a mocked store holds what the test gave it', () async {
    found = SharedPreferencesStorePlatform.instance;
    await mockPreferences({'version': 3});

    expect(await preferences.getVersion(), 3);
  });

  test('the next test finds the store the mock replaced, and none of its '
      'values', () async {
    expect(SharedPreferencesStorePlatform.instance, same(found));
    expect(await preferences.getVersion(), isNot(3));

    await mockRefusingPreferences();
    expect(SharedPreferencesStorePlatform.instance, isNot(same(found)));
  });

  test('a refusing store is replaced back the same way', () {
    expect(SharedPreferencesStorePlatform.instance, same(found));
  });
}
