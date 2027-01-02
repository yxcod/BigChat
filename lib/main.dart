import 'package:flutter_base/features/flash/flash.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/features/spark/spark_store.dart';
import 'features/updates/android_updates.dart';
import 'features/games/game_session.dart';
import 'features/account/application/safety_mode.dart';
import 'features/documents/document_source.dart';
import 'features/lan/lan_history.dart';
import 'features/games/games_page.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'shared/widgets/app_modal.dart';
import 'shared/widgets/jade_glass_scaffold.dart';
import './routes/routeIndex.dart';
import './utils/storageUtil.dart';
import './utils/GlobalNavigatorKey.dart';
import './core/config/app_config.dart';
import './app/theme/android_display_polish.dart';
import './app/theme/app_theme.dart';
import './app/theme/app_theme_controller.dart';
import './app/theme/app_effects_controller.dart';
import './app/widgets/app_launch_splash.dart';
import './utils/gloabl.dart';
import './utils/http.dart';
import './utils/WebSocketManager.dart';
import './core/network/app_connection_monitor.dart';
import './features/chat/domain/chat_realtime_event.dart';
import './features/groups/presentation/group_route_registry.dart';
import './features/location/data/app_location_service.dart';
import './features/settings/application/app_notification_feedback_service.dart';
import './features/privacy/application/privacy_settings_service.dart';

import './features/privacy/presentation/calculator_decoy_page.dart';
import './features/groups/application/group_notification_settings_service.dart';
import './model/friendRequestModel.dart';
import './core/navigation/app_route_observer.dart';
import './features/friends/application/friendship_realtime_service.dart';
import './core/notifications/push_notification_service.dart';
import './core/permissions/initial_permission_service.dart';
import './features/calls/application/call_coordinator.dart';
import './features/account/application/session_termination_event.dart';
import './features/moments/application/moment_notification_center.dart';
import './features/moments/domain/moment_interaction_notification.dart';
import './features/settings/data/app_settings_repository.dart';

class _AppBootstrapResult {
  const _AppBootstrapResult({
    required this.hasAuthenticatedSession,
    required this.initiallyPrivacyLocked,
  });

  final bool hasAuthenticatedSession;
  final bool initiallyPrivacyLocked;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );
  AppConfig.validate();
  // Read lightweight local storage first (~10ms) so the UHD animated splash
  // screen renders on Frame 1 with the user's last-worn suite & zero white wait.
  await StorageUtil.init();
  ShopCatalog.restoreCached();
  final initialSuite = Wardrobe.cachedStartupSuite();
  final initialWallFile = Wardrobe.cachedStartupWallpaperFile(initialSuite);

  runApp(
    AppLaunchGate<_AppBootstrapResult>(
      initialSuite: initialSuite,
      cachedWallpaperFile: initialWallFile,
      bootstrap: () async {
        final selection = AppConfig.autoRoute ? AppConfig.routes.start() : null;
        await selection;
        AppConfig.sessionToken = () => GlobalUtil().token;
        AppConfig.sessionAccount = () => GlobalUtil().userName;
        SafetyMode.enabled = true;
        var safetyReady = true;
        try {
          await SafetyMode.apply(await SafetyMode.fetch());
        } catch (_) {
          safetyReady = false;
        }
        await LanHistory.cleanInterrupted();
        await AppThemeController.instance.load();
        final hasAuthenticatedSession =
            safetyReady && await StorageUtil.restoreAuthenticatedSession();
        if (hasAuthenticatedSession) {
          GlobalUtil().hydrateUserInfoFromLocal();
          await Wardrobe.restoreCachedForCurrentUser();
          SparkStore.instance.restoreCachedForCurrentUser();
          unawaited(Wardrobe.sync());
          unawaited(SparkStore.instance.syncAll());
        } else {
          Wardrobe.clear();
          SparkStore.instance.clear();
          unawaited(
            PushNotificationService.instance.discardUnauthenticatedClick(),
          );
        }
        await PrivacySettingsService.instance.load();
        await GroupNotificationSettingsService.instance.load();
        await AppEffectsController.instance.load(
          ownerId: GlobalUtil().userName ?? '',
        );
        final privacySettings = PrivacySettingsService.instance.settings;
        await purgePrivatePreviews();
        return _AppBootstrapResult(
          hasAuthenticatedSession: hasAuthenticatedSession,
          initiallyPrivacyLocked: appRequiresPrivacyUnlock(
            hasAuthenticatedSession: hasAuthenticatedSession,
            privacyEnabled: privacySettings.enabled,
          ),
        );
      },
      onReady: (res) {
        unawaited(InitialPermissionService.instance.requestOnFirstLaunch());
        if (res.hasAuthenticatedSession) {
          unawaited(PushNotificationService.instance.initialize());
        }
      },
      builder: (context, res) => MyApp(
        initialRoute: appInitialRoute(res.hasAuthenticatedSession),
        initiallyPrivacyLocked: res.initiallyPrivacyLocked,
      ),
    ),
  );
}

String appInitialRoute(bool hasAuthenticatedSession) =>
    hasAuthenticatedSession ? '/mainWidget' : '/login';

bool appRequiresPrivacyUnlock({
  required bool hasAuthenticatedSession,
  required bool privacyEnabled,
}) => hasAuthenticatedSession && privacyEnabled;

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.connectionMonitor,
    this.initialRoute,
    this.connectionNoticeDelay = const Duration(seconds: 2),
    this.themeController,
    this.notificationFeedbackService,
    this.initiallyPrivacyLocked = false,
    this.privacyLockRequired,
    this.privacyClock,
  });

  final AppConnectionMonitor? connectionMonitor;
  final String? initialRoute;
  final Duration connectionNoticeDelay;
  final AppThemeController? themeController;
  final AppNotificationFeedbackService? notificationFeedbackService;
  final bool initiallyPrivacyLocked;
  final bool Function()? privacyLockRequired;
  final DateTime Function()? privacyClock;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  late final AppConnectionMonitor _connectionMonitor;
  late final AppThemeController _themeController;
  late final AppNotificationFeedbackService _notificationFeedbackService;
  AppConnectionStatus _lastConnectionStatus = AppConnectionStatus.unknown;
  AppConnectionStatus? _connectionNoticeStatus;
  late final WebSocketMessageSubscription _groupEventSubscription;
  Timer? _locationSyncTimer;
  Timer? _connectionNoticeTimer;
  Timer? _messageBannerTimer;
  OverlayEntry? _messageBannerEntry;
  bool _isAppForeground = true;
  bool _disconnectionNoticePresented = false;
  final Set<int> _handlingRemovedGroups = {};
  final Set<int> _handlingHistoryDeletedGroups = {};
  final FriendshipRealtimeService _friendshipRealtimeService =
      const FriendshipRealtimeService();
  late bool _privacyLockPending;
  int _lockGeneration = 0;
  bool _handlingSessionTermination = false;

  @override
  void initState() {
    super.initState();
    _privacyLockPending = widget.initiallyPrivacyLocked;
    GlobalUtil().setAppForeground(!_privacyLockPending);
    _connectionMonitor =
        widget.connectionMonitor ?? AppConnectionMonitor.instance;
    _themeController = widget.themeController ?? AppThemeController.instance;
    _notificationFeedbackService =
        widget.notificationFeedbackService ?? AppNotificationFeedbackService();
    // 添加应用生命周期监听
    WidgetsBinding.instance.addObserver(this);
    _lastConnectionStatus = _connectionMonitor.status;
    _connectionMonitor.addListener(_handleConnectionStatusChanged);
    _groupEventSubscription = WebSocketManager().addMessageListener(
      _handleGlobalGroupEvent,
    );
    CallCoordinator.instance.initialize();
    _scheduleUpdateCheck();
    HttpUtil.onSafetyLock = _checkSafety;
    _connectRestoredSession();
    unawaited(MomentNotificationCenter.instance.initialize());
    _locationSyncTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => _reconcileLocationPreference(),
    );
    _reconcileLocationPreference();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PushNotificationService.instance.flushPendingNavigation();
    });
  }

  void _connectRestoredSession() {
    final global = GlobalUtil();
    final userName = global.userName?.trim() ?? '';
    final token = global.token?.trim() ?? '';
    if (userName.isEmpty || token.isEmpty) return;
    unawaited(
      WebSocketManager()
          .connect(global.getChatWebSocketURL(userName))
          .catchError((Object error) {
            debugPrint('恢复登录后的 WebSocket 连接失败：$error');
          }),
    );
  }

  @override
  void dispose() {
    AppConfig.routes.foreground(false);
    // 移除应用生命周期监听
    HttpUtil.onSafetyLock = null;
    WidgetsBinding.instance.removeObserver(this);
    _connectionMonitor.removeListener(_handleConnectionStatusChanged);
    _groupEventSubscription.cancel();
    CallCoordinator.instance.dispose();
    _locationSyncTimer?.cancel();
    _connectionNoticeTimer?.cancel();
    _messageBannerTimer?.cancel();
    _messageBannerEntry?.remove();
    super.dispose();
  }

  bool _checkingSafety = false;
  Future<void> _checkSafety() async {
    if (!SafetyMode.enabled || _checkingSafety || _handlingSessionTermination) return;
    _checkingSafety = true;
    final session = GlobalUtil().token;
    try {
      final status = await SafetyMode.fetch();
      if (!mounted || session != GlobalUtil().token || _handlingSessionTermination) return;
      if (await SafetyMode.apply(status) && session != null && mounted) {
        await _terminateReplacedSession(const SessionTerminationEvent(
          title: '安全模式', message: '聊天记录已清理，请重新登录。'), preserveFiles: true);
      }
    } catch (_) {
      if (session != null && mounted) {
        await _terminateReplacedSession(const SessionTerminationEvent(
          title: '登录已暂停', message: '未能完成安全检查，请重新登录。'), preserveFiles: true);
      }
    } finally {
      _checkingSafety = false;
    }
  }

  void _handleGlobalGroupEvent(dynamic rawMessage) {
    if (rawMessage is! Map<String, dynamic>) return;
    if (rawMessage['type'] == 'flashPacket' || rawMessage['type'] == 'flashChanged') {
      unawaited(flash.receive(rawMessage));
      return;
    }
    final terminationEvent = SessionTerminationEvent.parse(rawMessage);
    if (terminationEvent != null) {
      unawaited(_terminateReplacedSession(terminationEvent,
        status: rawMessage['safety'] is Map ? rawMessage['safety'] as Map : null));
      return;
    }
    if (rawMessage['type'] == 'privacyMessageDestroy') {
      final rawId = rawMessage['msgId'];
      final msgId = rawId is num
          ? rawId.toInt()
          : int.tryParse(rawId?.toString() ?? '');
      if (msgId != null) GlobalUtil().destroyPrivacyMessage(msgId);
      return;
    }
    if (rawMessage['type'] == 'privacyMessageRead') {
      final rawId = rawMessage['msgId'];
      final msgId = rawId is num
          ? rawId.toInt()
          : int.tryParse(rawId?.toString() ?? '');
      final rawSeconds = rawMessage['destroyAfterSeconds'];
      final seconds = rawSeconds is num
          ? rawSeconds.toInt()
          : int.tryParse(rawSeconds?.toString() ?? '') ?? 10;
      if (msgId != null) {
        GlobalUtil().schedulePrivacyReadDestroy(msgId, seconds);
      }
      return;
    }
    if (rawMessage['type'] == 'momentInteraction') {
      unawaited(_handleMomentInteraction(rawMessage));
      return;
    }
    final event = ChatRealtimeEvent.parse(rawMessage);
    if (event.type == ChatRealtimeEventType.readReceipt ||
        event.type == ChatRealtimeEventType.groupReadReceipt) {
      GlobalUtil().receiveReadEvent(event);
      return;
    }
    if (event.type == ChatRealtimeEventType.friendRequestUpdated) {
      unawaited(_friendshipRealtimeService.handle(rawMessage));
    }
    unawaited(_handleIncomingMessageNotification(event));
    if (event.type == ChatRealtimeEventType.groupHistoryDeleted &&
        event.groupId > 0 &&
        _handlingHistoryDeletedGroups.add(event.groupId)) {
      unawaited(_handleGroupHistoryDeleted(event));
      return;
    }
    if (event.type != ChatRealtimeEventType.groupMemberRemoved ||
        event.groupId <= 0 ||
        !_handlingRemovedGroups.add(event.groupId)) {
      return;
    }
    unawaited(_handleRemovedFromGroup(event));
  }

  Future<void> _terminateReplacedSession(SessionTerminationEvent event,
      {Map? status, bool preserveFiles = false}) async {
    if (_handlingSessionTermination) return;
    _handlingSessionTermination = true;
    _dismissMessageBanner();
    WebSocketManager().disconnect();
    PushNotificationService.instance.endSession();
    GlobalUtil().resetSessionState();
    MomentNotificationCenter.instance.reset();
    try {
      if (status != null) await SafetyMode.apply(status);
    } catch (_) {
      // A verified pending cleanup is retried on launch or before login.
    }
    if (preserveFiles || status != null) {
      await StorageUtil.clearAuthenticatedSession();
    } else {
      await StorageUtil.logout();
    }
    Wardrobe.clearCachedStartup();
    _handlingSessionTermination = false;
    if (mounted) setState(() => _privacyLockPending = false);
    _scheduleUpdateCheck();
    if (!mounted) return;
    final navigator = GlobalNavigatorKey.navigatorState;
    if (navigator == null) return;
    navigator.pushNamedAndRemoveUntil('/login', (_) => false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final currentNavigator = GlobalNavigatorKey.navigatorState;
      if (currentNavigator == null || !currentNavigator.mounted) return;
      showAppDialog<void>(
        context: currentNavigator.context,
        barrierDismissible: false,
        builder: (dialogContext) => AppDialog(
          title: Text(event.title),
          content: Text(event.message),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _handleIncomingMessageNotification(
    ChatRealtimeEvent event,
  ) async {
    final global = GlobalUtil();
    final conversationKey = event.type == ChatRealtimeEventType.groupMessage
        ? GlobalUtil.groupConversationKey(event.groupId)
        : event.senderId;
    final conversationIsActive =
        conversationKey.isNotEmpty &&
        global.isConversationVisible(conversationKey);
    final notice = await _notificationFeedbackService.handle(
      event,
      appIsForeground: _isAppForeground && !_privacyLockPending,
      conversationIsActive: conversationIsActive,
    );
    if (!mounted || notice == null) return;
    _showMessageBanner(notice);
  }

  Future<void> _handleMomentInteraction(Map<String, dynamic> event) async {
    final notification = await MomentNotificationCenter.instance.handleRealtime(
      event,
    );
    if (!mounted ||
        !_isAppForeground ||
        _privacyLockPending ||
        notification == null) {
      return;
    }
    final ownerId = GlobalUtil().userName?.trim() ?? '';
    final settings = await AppSettingsRepository(ownerId: ownerId).load();
    if (!mounted || !settings.bannerEnabled) return;
    _showAppBanner(
      title: '${notification.displayActorName} ${notification.actionText}',
      body:
          notification.type == MomentInteractionType.comment &&
              notification.commentContent.trim().isNotEmpty
          ? notification.commentContent.trim()
          : '点击查看动态互动',
      icon: notification.type == MomentInteractionType.like
          ? Icons.favorite_rounded
          : Icons.mode_comment_rounded,
      onTap: () {
        GlobalNavigatorKey.navigatorState?.pushNamed('/momentNotifications');
      },
    );
  }

  void _showMessageBanner(AppMessageNotice notice) {
    _showAppBanner(
      title: notice.title,
      body: notice.body,
      icon: Icons.notifications_rounded,
      onTap: () {
        final navigator = GlobalNavigatorKey.navigatorState;
        if (navigator == null) return;
        if (notice.event.type == ChatRealtimeEventType.friendRequestUpdated) {
          navigator.pushNamed(
            '/friendAddManagerPage',
            arguments: const <FriendRequestModel>[],
          );
        } else if (notice.event.type == ChatRealtimeEventType.groupMessage) {
          navigator.pushNamed(
            '/groupChatDialog',
            arguments: {'groupId': notice.event.groupId, 'groupName': '群聊'},
          );
        } else {
          navigator.pushNamed('/chatDialog', arguments: notice.event.senderId);
        }
      },
    );
  }

  void _showAppBanner({
    required String title,
    required String body,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final navigator = GlobalNavigatorKey.navigatorState;
    if (navigator == null) return;
    final overlay = navigator.overlay;
    if (overlay == null) return;
    _dismissMessageBanner();
    _messageBannerEntry = OverlayEntry(
      builder: (context) {
        final palette = JadeGlassPalette.of(context);
        final skin = ShopSkin.of(context);
        final suite = skin.suite;
        final spec = skin.spec;
        final accent = palette.accentIcon;
        final radius = BorderRadius.circular(18);
        return Positioned(
          top: 6,
          left: 12,
          right: 12,
          child: SafeArea(
            bottom: false,
            child: Container(
              key: ValueKey('in_app_message_banner_suite_$suite'),
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: palette.isDark
                      ? [
                          Color.alphaBlend(
                            spec.accentLight.withValues(alpha: 0.22),
                            spec.darkBg,
                          ),
                          spec.darkBg.withValues(alpha: 0.96),
                        ]
                      : [
                          Color.alphaBlend(
                            spec.lightBg.withValues(alpha: 0.55),
                            Colors.white,
                          ),
                          Colors.white.withValues(alpha: 0.96),
                        ],
                ),
                border: Border.all(
                  color: suite != 0
                      ? spec.highlight.withValues(
                          alpha: palette.isDark ? 0.45 : 0.70,
                        )
                      : palette.glassCardBorder,
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (suite != 0 ? spec.accentLight : Colors.black)
                        .withValues(alpha: palette.isDark ? 0.36 : 0.16),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    _dismissMessageBanner();
                    onTap();
                  },
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: 4,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                spec.accentLight,
                                spec.highlight,
                                spec.accentEndLight,
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 11, 6, 11),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        accent.withValues(alpha: 0.22),
                                        spec.highlight.withValues(alpha: 0.32),
                                      ],
                                    ),
                                    border: Border.all(
                                      color: spec.highlight.withValues(
                                        alpha: 0.42,
                                      ),
                                      width: 0.9,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(icon, color: accent, size: 20),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: palette.textPrimary,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14.5,
                                              ),
                                            ),
                                          ),
                                          if (suite > 0) ...[
                                            const SizedBox(width: 6),
                                            Charm(suite, size: 13),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        body,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: palette.textSecondary,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: '关闭',
                                  onPressed: _dismissMessageBanner,
                                  icon: Icon(
                                    Icons.close_rounded,
                                    color: palette.textSecondary,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_messageBannerEntry!);
    _messageBannerTimer = Timer(
      const Duration(seconds: 4),
      _dismissMessageBanner,
    );
  }

  void _dismissMessageBanner() {
    _messageBannerTimer?.cancel();
    _messageBannerTimer = null;
    _messageBannerEntry?.remove();
    _messageBannerEntry = null;
  }

  Future<void> _handleRemovedFromGroup(ChatRealtimeEvent event) async {
    final groupId = event.groupId;
    GlobalUtil().clearGroupMembers(groupId);
    await GlobalUtil().deleteChatRecords(
      GlobalUtil.groupConversationKey(groupId),
    );
    if (!mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = GlobalNavigatorKey.navigatorState;
      if (navigator == null) {
        _handlingRemovedGroups.remove(groupId);
        return;
      }
      // The server persists the explanation in the system inbox.
      if (GroupRouteRegistry.isActive(groupId)) {
        navigator.pushNamedAndRemoveUntil('/mainWidget', (route) => false);
      }
      _handlingRemovedGroups.remove(groupId);
    });
  }

  Future<void> _handleGroupHistoryDeleted(ChatRealtimeEvent event) async {
    final groupId = event.groupId;
    await GlobalUtil().deleteChatRecords(
      GlobalUtil.groupConversationKey(groupId),
    );
    if (!mounted) {
      _handlingHistoryDeletedGroups.remove(groupId);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final navigator = GlobalNavigatorKey.navigatorState;
      if (navigator == null || !navigator.mounted) {
        _handlingHistoryDeletedGroups.remove(groupId);
        return;
      }
      final message =
          event.data['message']?.toString() ?? '群主或管理员已删除当前群聊的全部聊天记录';
      if (GroupRouteRegistry.isActive(groupId)) {
        await showAppDialog<void>(
          context: navigator.context,
          barrierDismissible: false,
          builder: (dialogContext) => AppDialog(
            title: const Text('群聊通知'),
            content: Text(message),
            actions: [
              AppModalAction(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('知道了'),
              ),
            ],
          ),
        );
        if (navigator.mounted) {
          navigator.pushNamedAndRemoveUntil('/mainWidget', (_) => false);
        }
      } else {
        ScaffoldMessenger.maybeOf(navigator.context)?.showSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 3),
          ),
        );
      }
      _handlingHistoryDeletedGroups.remove(groupId);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // 监听多个可能表示应用即将关闭的状态
    switch (state) {
      case AppLifecycleState.paused:
        // 应用进入后台
        debugPrint('应用进入后台');
        _enterBackground();
        unawaited(GlobalUtil().flushChatRecordsToLocal());
        break;
      case AppLifecycleState.inactive:
        // 应用变为非活动状态
        debugPrint('应用变为非活动状态');
        _enterBackground();
        break;
      case AppLifecycleState.hidden:
        _enterBackground();
        break;
      case AppLifecycleState.detached:
        // 应用即将被销毁
        debugPrint('应用即将被销毁');
        _enterBackground();
        break;
      case AppLifecycleState.resumed:
        AppConfig.routes.foreground(true);
        unawaited(_checkSafety());
        _isAppForeground = true;
        _scheduleUpdateCheck();
        GlobalUtil().setAppForeground(!_privacyLockPending);
        _connectionMonitor.setAppActive(true);
        WebSocketManager().resumeConnection();
        _reconcileLocationPreference();
        unawaited(MomentNotificationCenter.instance.refreshUnreadCount());
        unawaited(PushNotificationService.instance.updateAppForeground(true));
        if (_privacyLockPending && mounted) {
          // 根节点锁屏必须参与当前帧构建，不能先展示主界面再跳转锁屏页。
          setState(() {});
        }
        break;
    }
  }

  void _enterBackground() {
    AppConfig.routes.foreground(false);
    _isAppForeground = false;
    GlobalUtil().setAppForeground(false);
    _dismissMessageBanner();
    _connectionMonitor.setAppActive(false);
    unawaited(PushNotificationService.instance.updateAppForeground(false));
    _connectionNoticeTimer?.cancel();
    _connectionNoticeTimer = null;
    _disconnectionNoticePresented = false;
    var privacyGateChanged = false;
    if (_requiresPrivacyGate()) {
      privacyGateChanged = true;
      _privacyLockPending = true;
      _lockGeneration++;
      FocusManager.instance.primaryFocus?.unfocus();
    }
    if (_connectionNoticeStatus != null && mounted) {
      setState(() => _connectionNoticeStatus = null);
    } else if (privacyGateChanged && mounted) {
      // 在应用真正进入后台前绘制隐私锁，保证系统保留的最后一帧不是业务界面。
      setState(() {});
    }
  }

  bool _requiresPrivacyGate() {
    final override = widget.privacyLockRequired;
    if (override != null) return override();
    final privacy = PrivacySettingsService.instance.settings;
    return privacy.enabled && (GlobalUtil().userName ?? '').isNotEmpty;
  }

  @override
  Future<bool> didPopRoute() async => _privacyLockPending;

  void _scheduleUpdateCheck() {
    if (!AndroidUpdates.enabled) return;
    Future<void>.delayed(const Duration(seconds: 4), () {
      bool safe() => mounted && _isAppForeground && !_privacyLockPending &&
          !GameSession.current.active && CallCoordinator.instance.activeSession.value == null &&
          GlobalNavigatorKey.navigatorState?.canPop() == false;
      if (!safe()) return;
      final context = GlobalNavigatorKey.navigatorState?.overlay?.context;
      if (context != null && context.mounted) {
        AndroidUpdates.check(context, automatic: safe);
      }
    });
  }

  void _completePrivacyUnlock() {
    if (!mounted || !_isAppForeground || !_privacyLockPending) return;
    GlobalUtil().setAppForeground(true);
    setState(() => _privacyLockPending = false);
    PushNotificationService.instance.flushPendingNavigation();
    _scheduleUpdateCheck();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_privacyLockPending && _isAppForeground) {
        GlobalUtil().privacyUnlocked.value++;
      }
    });
  }

  void _reconcileLocationPreference() {
    if ((GlobalUtil().userName ?? '').isEmpty) return;
    unawaited(
      AppLocationService().reconcileServerPreference().catchError((_) {}),
    );
  }

  void _handleConnectionStatusChanged() {
    final currentStatus = _connectionMonitor.status;
    final previousStatus = _lastConnectionStatus;
    if (currentStatus == previousStatus) {
      return;
    }
    _lastConnectionStatus = currentStatus;

    if (currentStatus == AppConnectionStatus.disconnected) {
      if (!_isAppForeground) return;
      _connectionNoticeTimer?.cancel();
      _connectionNoticeTimer = Timer(widget.connectionNoticeDelay, () {
        if (!mounted ||
            !_isAppForeground ||
            _connectionMonitor.status != AppConnectionStatus.disconnected) {
          return;
        }
        setState(() {
          _disconnectionNoticePresented = true;
          _connectionNoticeStatus = AppConnectionStatus.disconnected;
        });
      });
    } else if (currentStatus == AppConnectionStatus.connected &&
        previousStatus == AppConnectionStatus.disconnected) {
      unawaited(_checkSafety());
      _connectionNoticeTimer?.cancel();
      _connectionNoticeTimer = null;
      if (mounted && _isAppForeground && _disconnectionNoticePresented) {
        setState(() {
          _connectionNoticeStatus = AppConnectionStatus.connected;
        });
      }
    }
  }

  void _dismissConnectionNotice() {
    if (mounted) {
      setState(() {
        if (_connectionNoticeStatus == AppConnectionStatus.connected) {
          _disconnectionNoticePresented = false;
        }
        _connectionNoticeStatus = null;
      });
    }
  }

  Widget _buildConnectionNotice() {
    final disconnected =
        _connectionNoticeStatus == AppConnectionStatus.disconnected;
    return Positioned.fill(
      child: Stack(
        children: [
          ModalBarrier(
            dismissible: true,
            onDismiss: _dismissConnectionNotice,
            color: appModalBarrier,
          ),
          Center(
            child: AppDialog(
              title: Text(disconnected ? '连接已断开' : '连接已恢复'),
              content: Text(
                disconnected ? '正在自动重连。你可以重新检测线路，或切换网络后重试。' : '网络和服务器连接已恢复。',
              ),
              actions: [
                if (disconnected)
                  AppModalAction(
                    secondary: true,
                    onPressed: _dismissConnectionNotice,
                    child: const Text('稍后'),
                  ),
                AppModalAction(
                  onPressed: disconnected
                      ? () async {
                          _dismissConnectionNotice();
                          if (AppConfig.autoRoute) {
                            await AppConfig.routes.refresh(manual: true);
                          }
                          if (!mounted || !_connectionMonitor.isAppActive) {
                            return;
                          }
                          WebSocketManager().reconnectNow();
                          await _connectionMonitor.checkNow();
                        }
                      : _dismissConnectionNotice,
                  child: Text(disconnected ? '重新连接' : '知道了'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _themeController,
        Wardrobe.applied,
        ShopCatalog.version,
      ]),
      builder: (context, _) => MaterialApp(
        title: "全信",
        theme: ShopSkin(Wardrobe.applied.value).apply(AppTheme.light),
        darkTheme: ShopSkin(Wardrobe.applied.value).apply(AppTheme.dark),
        themeMode: isDarkLockedSuite(Wardrobe.applied.value.first)
            ? ThemeMode.dark
            : _themeController.themeMode,
        navigatorKey: GlobalNavigatorKey.navigatorKey,
        navigatorObservers: [appRouteObserver],
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        initialRoute:
            widget.initialRoute ??
            appInitialRoute(
              (GlobalUtil().userName ?? '').isNotEmpty &&
                  (GlobalUtil().token ?? '').isNotEmpty,
            ),
        routes: getRoutes(),
        onGenerateRoute: generateRoute,
        builder: (context, child) => AndroidDisplayAdapter(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: _privacyLockPending,
                child: ExcludeFocus(
                  excluding: _privacyLockPending,
                  child: TickerMode(
                    enabled: !_privacyLockPending,
                    child: Overlay(
                      initialEntries: [
                        OverlayEntry(
                          builder: (context) => Stack(
                            children: [
                              if (child != null)
                                Positioned.fill(
                                  child: TapSparkles(child: child),
                                ),
                              const Positioned.fill(child: GameFloat()),
                              if (_connectionNoticeStatus != null)
                                _buildConnectionNotice(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_privacyLockPending)
                CalculatorDecoyPage(
                  key: ValueKey(_lockGeneration),
                  clock: widget.privacyClock,
                  onUnlocked: _completePrivacyUnlock,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
