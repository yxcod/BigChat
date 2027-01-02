import '../../features/square/square.dart';
import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/features/spark/spark_store.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'friendsPage.dart';
import 'chatPage.dart';
import 'ProfilePage.dart';
import '../../api/getChatMessagesAPI.dart';
import '../../utils/gloabl.dart';
import '../../utils/WebSocketManager.dart';
import '../../features/games/game_history.dart';
import '../../features/chat/domain/chat_message_mapper.dart';
import '../../model/messageModel.dart';
import 'main_glass_navigation.dart';
import '../../features/moments/application/moment_notification_center.dart';

class BigchatMainPage extends StatefulWidget {
  const BigchatMainPage({super.key, this.autoRefresh = true});

  final bool autoRefresh;

  @override
  State<BigchatMainPage> createState() => _BigchatMainPageState();
}

class _BigchatMainPageState extends State<BigchatMainPage>
    with WidgetsBindingObserver {
  final List<Friend> _friends = [];
  final List<Chat> _chats = [];

  Timer? _squareTimer;
  int _currentIndex = 0;
  int _totalUnreadCount = 0;
  bool _wasBackgrounded = false;
  WebSocketStatusSubscription? _historyConnection;
  final MomentNotificationCenter _momentNotificationCenter =
      MomentNotificationCenter.instance;

  void _onUnreadCountChanged(int count) {
    setState(() {
      _totalUnreadCount = count;
    });
  }

  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    if (widget.autoRefresh) {
      unawaited(Wardrobe.sync());
      unawaited(SparkStore.instance.syncAll());
    }
    WidgetsBinding.instance.addObserver(this);
    _momentNotificationCenter.addListener(_handleMomentNotificationChanged);
    squareUnread.addListener(_handleMomentNotificationChanged);
    if (widget.autoRefresh) {
      _squareTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (!_wasBackgrounded) refreshSquareBadge();
      });
      refreshSquareBadge();
    }
    _pages = [
      Chatpage(
        chatList: _chats,
        onUnreadCountChanged: _onUnreadCountChanged,
        autoRefresh: widget.autoRefresh,
      ),
      Friendspage(friendListDate: _friends, autoRefresh: widget.autoRefresh),
      const SizedBox.shrink(),
      const ProfilePage(),
    ];

    // 在页面构建完成后获取未读消息
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.autoRefresh) {
        _fetchUnreadMessages();
        unawaited(GameHistory.instance.syncAll());
        _historyConnection = WebSocketManager().addStatusListener((status) {
          if (status == WebSocketStatus.connected) {
            unawaited(GameHistory.instance.syncAll(pendingOnly: true));
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _squareTimer?.cancel();
    squareUnread.removeListener(_handleMomentNotificationChanged);
    _historyConnection?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _momentNotificationCenter.removeListener(_handleMomentNotificationChanged);
    super.dispose();
  }

  void _handleMomentNotificationChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _wasBackgrounded = true;
      return;
    }
    if (state == AppLifecycleState.resumed && _wasBackgrounded) {
      _wasBackgrounded = false;
      if (widget.autoRefresh) {
        refreshSquareBadge();
        unawaited(Wardrobe.sync());
        unawaited(SparkStore.instance.syncAll());
        unawaited(_fetchUnreadMessages());
        unawaited(GameHistory.instance.syncAll(pendingOnly: true));
      }
    }
  }

  // 不再在chatMainWidget中直接加载聊天记录，而是由chatPage在获取会话列表后负责加载

  // 获取未读消息
  Future<void> _fetchUnreadMessages() async {
    try {
      final globalUtil = GlobalUtil();
      final userName = globalUtil.userName;

      if (userName == null) {
        debugPrint('当前用户未登录，无法获取未读消息');
        return;
      }

      debugPrint('正在获取未读消息...');
      final List<MessageModel> unreadMessages = await getUnReadChatMessagesApi(
        userName: userName,
      );

      debugPrint('获取到未读消息：${unreadMessages.length}条');

      // Push contains a truncated preview. Recover the full body (including
      // the room link) from history, preserving messages received in flight.
      final byPeer = <String, List<Message>>{};
      for (final record in unreadMessages) {
        final peer = record.senderName ?? '';
        if (peer.isEmpty ||
            record.receiverName != userName ||
            (record.msgId ?? 0) <= 0) {
          continue;
        }
        byPeer
            .putIfAbsent(peer, () => [])
            .add(
              ChatMessageMapper.fromPrivateRecord(
                record,
                currentUserId: userName,
              ),
            );
      }
      for (final entry in byPeer.entries) {
        if (!mounted || globalUtil.userName != userName) return;
        final peer = entry.key;
        await globalUtil.hydrateChatRecords(peer);
        if (!mounted || globalUtil.userName != userName) return;
        await globalUtil.mergeChatRecords(
          peer,
          entry.value,
          restoreUnread: true,
        );
      }

      debugPrint('未读消息处理完成');
    } catch (e) {
      debugPrint('获取未读消息失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: Offstage(
        offstage: MediaQuery.viewInsetsOf(context).bottom > 0,
        child: MainGlassNavigation(
          currentIndex: _currentIndex,
          squareUnread: squareUnread.value,
          unreadCount: _totalUnreadCount,
          hasNewMoments: _momentNotificationCenter.hasUnread,
          onSelected: (index) {
            FocusManager.instance.primaryFocus?.unfocus();
            if (index == 2) _pages[2] = const SquarePage();
            GlobalUtil().isOnChatTab = index == 0;
            if (_currentIndex != index) setState(() => _currentIndex = index);
          },
        ),
      ),
    );
  }
}
