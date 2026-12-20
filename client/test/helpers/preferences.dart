import 'package:fl_clash/common/preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// Backs [preferences] with a fresh in-memory store holding [values].
Future<void> mockPreferences([Map<String, Object> values = const {}]) {
  _restoreOnceTestEnds();
  SharedPreferences.setMockInitialValues(values);
  return preferences.rebind();
}

class RefusingPreferencesStore extends InMemorySharedPreferencesStore {
  RefusingPreferencesStore() : super.empty();

  var refuse = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      !refuse && await super.setValue(valueType, key, value);
}

/// Backs [preferences] with an empty store whose writes fail once told to.
Future<RefusingPreferencesStore> mockRefusingPreferences() async {
  final store = RefusingPreferencesStore();
  _restoreOnceTestEnds();
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = store;
  await preferences.rebind();
  return store;
}

// Files in one entrypoint share an isolate: the next one must find the store
// this test replaced, not the values it stored.
void _restoreOnceTestEnds() {
  final found = SharedPreferencesStorePlatform.instance;
  addTearDown(() {
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = found;
    return preferences.rebind();
  });
}
