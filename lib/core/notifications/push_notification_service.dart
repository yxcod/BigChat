import '../../features/square/square.dart';
import "package:flutter_base/features/plans/plans.dart";
import 'dart:async';
import 'push_delivery.dart';
import '../../api/getGroupInfoAPI.dart';
import '../../api/getInfoAPI.dart';
import '../../features/groups/data/group_data_cache.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:jpush_flutter/jpush_flutter.dart';
import 'package:jpush_flutter/jpush_interface.dart';

import '../../features/calls/application/call_coordinator.dart';
import '../../features/settings/data/app_settings_repository.dart';
import '../../utils/GlobalNavigatorKey.dart';
import '../../utils/gloabl.dart';
import '../../utils/http.dart';

class PushNotificationService {
  PushNotificationService._()
    : isSupported = !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @visibleForTesting
  PushNotificationService.androidForTest() : isSupported = true;

  static final PushNotificationService instance = PushNotificationService._();

  JPushFlutterInterface? _jpush;
  String _registrationId = '';
  Map<String, dynamic>? _pendingOpen;
  bool _initialized = false;
  bool _apnsReady = false;
  static const _iosKey = String.fromEnvironment('QX_JPUSH_APP_KEY');
  static const _aps = String.fromEnvironment('QX_APS_ENVIRONMENT');
  static const _clicks = MethodChannel('com.yxcod.bigchat/push_click');
  PushStateSync? _sync;
  CancelToken? _cancel;
  String _owner = '';
  bool _foreground = true;
  bool _scheduled = false;
  int _generation = 0;
  int _click = 0;

  void endSession() {
    _generation++;
    _click++;
    _owner = '';
    _pendingOpen = null;
    _sync?.close();
    _sync = null;
    _cancel?.cancel();
    _cancel = null;
  }

  // Consume stale launches on the login screen; they must not cross accounts.
  Future<void> discardUnauthenticatedClick() async {
    if (isSupported) await _takeClick();
  }

  Future<void> _takeClick() async {
    final generation = _generation;
    try {
      final event = await _clicks.invokeMapMethod<String, dynamic>('take');
      if (event != null && generation == _generation && _owner.isNotEmpty) {
        await _openNotification(event);
      }
    } on MissingPluginException {
      return;
    } on PlatformException {
      debugPrint('读取通知入口失败');
    }
  }

  final bool isSupported;

  Future<void> initialize() async {
    if (!isSupported) return;
    final owner = GlobalUtil().userName?.trim() ?? '';
    if (owner.isEmpty) return;
    if (_owner != owner) {
      endSession();
      _owner = owner;
      final phase = WidgetsBinding.instance.lifecycleState;
      _foreground = phase == null || phase == AppLifecycleState.resumed;
      _cancel = CancelToken();
      _sync = PushStateSync(_sendState, renewForeground: Platform.isAndroid);
    }
    _clicks.setMethodCallHandler((call) async {
      if (call.method == 'available') await _takeClick();
    });
    unawaited(_takeClick());
    if (_initialized) {
      await syncAuthenticatedSession();
      return;
    }
    if (Platform.isIOS &&
        (_iosKey.isEmpty || !{'development', 'production'}.contains(_aps))) {
      debugPrint('此安装包未配置 Apple 推送');
      return;
    }
    final pushKey = Platform.isIOS
        ? _iosKey
        : await const MethodChannel(
            'com.yxcod.bigchat/sdk',
          ).invokeMethod<String>('pushKey');
    if (_owner != owner || pushKey == null || pushKey.isEmpty || _initialized) {
      return;
    }
    _initialized = true;
    final jpush = JPush.newJPush();
    _jpush = jpush;
    jpush.addEventHandler(
      onReceiveNotification: (_) async {},
      onReceiveMessage: (_) async {},
      onOpenNotification: (event) async => _openNotification(event),
      onConnected: (event) async {
        if (event['result'] == false || _owner.isEmpty) return;
        _registrationId = '';
        await syncAuthenticatedSession();
      },
      onReceiveNotificationAuthorization: (_) async {},
      onNotifyMessageUnShow: (_) async {},
      onInAppMessageClick: (_) async {},
      onInAppMessageShow: (_) async {},
      onNotifyButtonClick: (_) async {},
      onCommandResult: (_) async {},
      onReceiveDeviceToken: (event) async {
        if (!Platform.isIOS ||
            (event['deviceToken']?.toString() ?? '').isEmpty) {
          return;
        }
        _apnsReady = true;
        await syncAuthenticatedSession();
      },
      onVoipMessage: (_) async {},
    );
    // 只在已有有效登录会话后调用；此时用户已经同意内部用户协议。
    jpush.setAuth(enable: true);
    jpush.setup(
      appKey: pushKey,
      channel: 'developer-default',
      production: !Platform.isIOS || _aps == 'production',
      debug: !kReleaseMode,
    );
    if (Platform.isIOS) {
      jpush.setUnShowAtTheForeground(unShow: true);
      jpush.applyPushAuthority();
    } else {
      jpush.requestRequiredPermission();
    }
    await syncAuthenticatedSession();
  }

  Future<void> syncAuthenticatedSession() async {
    if (!_initialized || (Platform.isIOS && !_apnsReady)) return;
    await _sync?.update(_foreground, register: true);
  }

  Future<void> updateAppForeground(bool foreground) async {
    if (!isSupported) return;
    final changed = _foreground != foreground;
    _foreground = foreground;
    if (foreground) flushPendingNavigation();
    if (!changed || !_initialized || (Platform.isIOS && !_apnsReady)) return;
    await _sync?.update(foreground);
  }

  Future<bool> _sendState(bool foreground, bool register) async {
    final owner = _owner;
    final generation = _generation;
    final cancel = _cancel;
    bool current() =>
        generation == _generation &&
        owner.isNotEmpty &&
        owner == GlobalUtil().userName;
    if (!current()) return false;
    final id = await _resolveRegistrationId();
    if (id.isEmpty || !current()) return false;
    final data = <String, dynamic>{'userName': owner, 'registrationId': id};
    if (register) {
      final settings = await AppSettingsRepository(ownerId: owner).load();
      if (!current()) return false;
      data.addAll({
        'platform': Platform.isIOS
            ? (_aps == 'production' ? 'ios' : 'ios_dev')
            : 'android',
        'deviceId': Platform.isAndroid ? 'lease:$id' : id,
        'bannerEnabled': settings.bannerEnabled,
        'soundEnabled': settings.messageSoundEnabled,
        'vibrationEnabled': settings.vibrationEnabled,
      });
    }
    data['appForeground'] = foreground;
    final response = await HttpUtil().post(
      register ? '/api/push/register' : '/api/push/appState',
      data: data,
      cancelToken: cancel,
    );
    return response.data is Map && response.data['code'] == 100;
  }

  Future<void> unregisterCurrentUser() async {
    if (!isSupported) return;
    final userName = GlobalUtil().userName?.trim() ?? '';
    endSession();
    final registrationId = await _resolveRegistrationId();
    if (userName.isEmpty || registrationId.isEmpty) return;
    try {
      await HttpUtil().post(
        '/api/push/unregister',
        data: {'userName': userName, 'registrationId': registrationId},
      );
    } catch (error) {
      debugPrint('推送设备注销失败：$error');
    }
  }

  Future<String> _resolveRegistrationId() async {
    if (_registrationId.isNotEmpty) return _registrationId;
    try {
      final sdk = _jpush;
      if (sdk == null) return '';
      // JPush may never complete this call after a failed device registration.
      // Bound the wait so push failures cannot block local sign-out.
      final id = await sdk.getRegistrationID().timeout(
        const Duration(seconds: 3),
        onTimeout: () => '',
      );
      if (id.trim().isNotEmpty) _registrationId = id.trim();
    } catch (error) {
      debugPrint('获取极光 Registration ID 失败：$error');
    }
    return _registrationId;
  }

  Future<void> _openNotification(Map<String, dynamic> event) async {
    final extras = pushPayload(event);
    if (extras.isEmpty || _owner.isEmpty) return;
    _click++;
    _pendingOpen = extras;
    flushPendingNavigation();
  }

  bool get _ready =>
      _foreground &&
      GlobalUtil().isAppForeground &&
      _owner.isNotEmpty &&
      _owner == GlobalUtil().userName &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  void flushPendingNavigation() {
    if (_scheduled || _pendingOpen == null || !_ready) return;
    _scheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _scheduled = false;
      final navigator = GlobalNavigatorKey.navigatorState;
      final event = _pendingOpen;
      if (event == null || !_ready || navigator == null || !navigator.mounted) {
        return;
      }
      _pendingOpen = null;
      unawaited(_navigate(navigator, event));
    });
    binding.ensureVisualUpdate();
  }

  Future<void> _navigate(
    NavigatorState navigator,
    Map<String, dynamic> extras,
  ) async {
    final type = extras['eventType'];
    if (type == 'square') {
      navigator.push(MaterialPageRoute(builder: (_) => const SquareInbox()));
      return;
    }
    if (type == 'plan') {
      final id = extras['planId']?.toString() ?? '';
      if (RegExp(r'^[1-9][0-9]{0,19}$').hasMatch(id)) {
        openPlan(
          navigator.context,
          id,
          navigator: navigator,
          station: int.tryParse('${extras["station"]}'),
        );
      }
    } else if (type == 'videoCallInvite' || type == 'groupVideoCallInvite') {
      CallCoordinator.instance.handleExternalInvite(extras);
    } else if (type == 'friendRequest' || type == 'friendRequestUpdated') {
      navigator.pushNamed('/friendAddManagerPage', arguments: const []);
    } else if (type == 'momentInteraction') {
      navigator.pushNamed('/momentNotifications');
    } else {
      final owner = _owner;
      final click = _click;
      final chat = pushChatDestination(extras, owner);
      if (chat == null || GlobalUtil().isConversationVisible(chat.key)) return;
      // Activity intents are external inputs. Resolve membership in the current
      // account before entering a conversation or generating a read receipt.
      try {
        if (chat.route == '/chatDialog') {
          if (!GlobalUtil().hasFriend(chat.key)) {
            final info = await getUserInfoApi(owner);
            if (!(info.friendListData ?? []).any(
              (f) => f.userName == chat.key,
            )) {
              return;
            }
          }
        } else {
          final args = chat.arguments as Map<String, dynamic>;
          final id = args['groupId'];
          var group = GroupDataCache()
              .loadGroups(owner)
              .where((g) => g.groupId == id)
              .firstOrNull;
          group ??= (await getGroups(
            owner,
          )).where((g) => g.groupId == id).firstOrNull;
          if (group == null || group.isActive != 1) return;
          if (group.groupName.isNotEmpty) args['groupName'] = group.groupName;
        }
      } catch (_) {
        debugPrint('通知会话暂时无法确认');
        return;
      }
      if (click != _click || !navigator.mounted || owner != _owner) return;
      if (!_ready) {
        _pendingOpen = extras;
        return;
      }
      if (!GlobalUtil().isConversationVisible(chat.key)) {
        navigator.pushNamed(chat.route, arguments: chat.arguments);
      }
    }
  }
}
