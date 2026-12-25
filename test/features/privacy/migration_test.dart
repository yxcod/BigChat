import 'package:flutter_base/features/privacy/application/privacy_settings_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('升级清理旧手势数据并保留各账号开关及消息销毁参数', () async {
    SharedPreferences.setMockInitialValues({
      'app_settings_a_privacy_mode': true,
      'privacy_a_gesture_salt': 'legacy',
      'privacy_a_gesture_digest': 'legacy',
      'privacy_a_read_seconds': '15',
      'privacy_a_unread_seconds': '120',
      'app_settings_b_privacy_mode': true,
    });
    final s = PrivacySettingsService.instance;
    await s.load(ownerId: 'a');
    expect(s.enabled, true);
    expect(s.settings.readDestroySeconds, 15);
    expect(s.settings.unreadDestroySeconds, 120);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('privacy_a_gesture_salt'), false);
    expect(prefs.containsKey('privacy_a_gesture_digest'), false);
    await s.setEnabled(false);
    await s.load(ownerId: 'b');
    expect(s.enabled, true);
    await s.load(ownerId: 'a');
    expect(s.enabled, false);
  });
}
