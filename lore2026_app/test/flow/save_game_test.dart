import 'package:flutter_test/flutter_test.dart';
import 'package:lore2026_app/application/save_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The plugin's platform interface lets the test simulate a rejected disk write.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _RejectingStore extends InMemorySharedPreferencesStore {
  _RejectingStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('saveGame propagates a rejected write as failure', () async {
    final oldStore = SharedPreferencesStorePlatform.instance;
    SharedPreferences.setMockInitialValues({});
    addTearDown(() {
      SharedPreferences.setMockInitialValues({});
      SharedPreferencesStorePlatform.instance = oldStore;
    });
    SharedPreferencesStorePlatform.instance = _RejectingStore();

    expect(await HDSaveManager.saveGame(0), isFalse);
  });
}
