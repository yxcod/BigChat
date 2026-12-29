import 'package:flutter/foundation.dart';

import '../../features/settings/data/app_settings_repository.dart';

/// Global reactive controller for the user's "动态特效" preference.
///
/// Widgets in `jade_glass_effects.dart` and `swipe_action_cell.dart` observe
/// this controller so toggling the setting takes effect immediately without
/// restarting the app.
class AppEffectsController extends ChangeNotifier {
  AppEffectsController({bool initialEnabled = true})
    : _enabled = initialEnabled;

  static final AppEffectsController instance = AppEffectsController();

  bool _enabled;
  bool get enabled => _enabled;

  Future<void> load({String ownerId = ''}) async {
    final settings = await AppSettingsRepository(ownerId: ownerId).load();
    setLocalEnabled(settings.dynamicEffectsEnabled);
  }

  void setLocalEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
  }

  Future<void> setEnabled(
    bool value, {
    AppSettingsRepository? repository,
    String ownerId = '',
  }) async {
    setLocalEnabled(value);
    final repo = repository ?? AppSettingsRepository(ownerId: ownerId);
    await repo.setDynamicEffectsEnabled(value);
  }
}
