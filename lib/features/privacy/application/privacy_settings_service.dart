import 'package:flutter/foundation.dart';

import '../../../utils/gloabl.dart';
import '../../../utils/storageUtil.dart';
import '../domain/privacy_settings.dart';

class PrivacySettingsService extends ChangeNotifier {
  PrivacySettingsService._();

  static final PrivacySettingsService instance = PrivacySettingsService._();

  PrivacySettings _settings = const PrivacySettings();
  String _ownerId = '';

  PrivacySettings get settings => _settings;
  bool get enabled => _settings.enabled;

  String _key(String name) =>
      'privacy_${Uri.encodeComponent(_ownerId.isEmpty ? 'device' : _ownerId)}_$name';

  Future<void> load({String? ownerId}) async {
    await StorageUtil.init();
    _ownerId = (ownerId ?? GlobalUtil().userName ?? '').trim();
    _settings = PrivacySettings(
      enabled: StorageUtil.getBool(_appSettingsKey('privacy_mode')) ?? false,
      readDestroySeconds:
          int.tryParse(StorageUtil.getString(_key('read_seconds')) ?? '') ?? 10,
      unreadDestroySeconds:
          int.tryParse(StorageUtil.getString(_key('unread_seconds')) ?? '') ??
          180,
    );
    final legacyKeys = [_key('gesture_salt'), _key('gesture_digest')];
    for (final key in legacyKeys) {
      if (StorageUtil.getString(key) != null) await StorageUtil.remove(key);
    }
    notifyListeners();
  }

  String _appSettingsKey(String name) =>
      'app_settings_${Uri.encodeComponent(_ownerId.isEmpty ? 'device' : _ownerId)}_$name';

  Future<void> setEnabled(bool value) async {
    _settings = _settings.copyWith(enabled: value);
    await StorageUtil.setBool(_appSettingsKey('privacy_mode'), value);
    notifyListeners();
  }

  Future<void> setDestroyDelays({
    required int readSeconds,
    required int unreadSeconds,
  }) async {
    _settings = _settings.copyWith(
      readDestroySeconds: readSeconds,
      unreadDestroySeconds: unreadSeconds,
    );
    await StorageUtil.setString(
      _key('read_seconds'),
      _settings.readDestroySeconds.toString(),
    );
    await StorageUtil.setString(
      _key('unread_seconds'),
      _settings.unreadDestroySeconds.toString(),
    );
    notifyListeners();
  }
}
