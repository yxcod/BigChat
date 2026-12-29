import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/cache/app_image_cache.dart';
import '../features/calls/application/call_coordinator.dart';
import '../features/calls/domain/call_signal.dart';
import '../features/calls/presentation/call_suite_backdrop.dart';
import '../features/star_shop/skin.dart';
import '../utils/gloabl.dart';

class VideoCallInviteWaitingPage extends StatelessWidget {
  const VideoCallInviteWaitingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final coordinator = CallCoordinator.instance;
    final spec = ShopSkin.of(context).spec;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          final session = coordinator.activeSession.value;
          if (session?.isCaller == true) {
            coordinator.cancelOutgoing();
          } else {
            coordinator.rejectIncoming();
          }
        },
        child: ValueListenableBuilder<AppCallSession?>(
          valueListenable: coordinator.activeSession,
          builder: (context, session, _) {
            if (session == null) {
              return Scaffold(
                backgroundColor: spec.darkBg,
                body: const CallSuiteBackdrop(),
              );
            }
            return Scaffold(
              backgroundColor: spec.darkBg,
              body: _CallLobbyBody(session: session),
            );
          },
        ),
      ),
    );
  }
}

class _CallLobbyBody extends StatelessWidget {
  const _CallLobbyBody({required this.session});

  final AppCallSession session;

  @override
  Widget build(BuildContext context) {
    final spec = ShopSkin.of(context).spec;
    final signal = session.signal;
    final incoming = !session.isCaller;
    final title = signal.isGroup
        ? (signal.groupName.isEmpty ? '群视频通话' : signal.groupName)
        : _peerDisplayName(signal, incoming: incoming);
    final status = signal.isGroup
        ? (incoming ? '${signal.senderName} 邀请你加入群视频' : '正在邀请群成员…')
        : (incoming ? '邀请你进行视频通话' : '正在等待对方接听…');
    return Stack(
      fit: StackFit.expand,
      children: [
        const CallSuiteBackdrop(),
        SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 2),
              _CallAvatar(
                signal: signal,
                incoming: incoming,
                title: title,
                spec: spec,
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    shadows: [
                      Shadow(
                        color: Color(0x66000000),
                        blurRadius: 12,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: spec.deep.withValues(alpha: 0.48),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: spec.highlight.withValues(alpha: 0.34),
                    width: 0.9,
                  ),
                ),
                child: Text(
                  status,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const Spacer(flex: 3),
              if (incoming)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _RoundCallAction(
                      label: '拒绝',
                      icon: Icons.call_end_rounded,
                      colors: const [Color(0xFFF05252), Color(0xFFD92D20)],
                      onTap: CallCoordinator.instance.rejectIncoming,
                    ),
                    _RoundCallAction(
                      label: '接听',
                      icon: Icons.videocam_rounded,
                      colors: [spec.accentLight, spec.accentEndLight],
                      onTap: CallCoordinator.instance.acceptIncoming,
                    ),
                  ],
                )
              else
                _RoundCallAction(
                  label: '取消',
                  icon: Icons.call_end_rounded,
                  colors: const [Color(0xFFF05252), Color(0xFFD92D20)],
                  onTap: CallCoordinator.instance.cancelOutgoing,
                ),
              const SizedBox(height: 54),
            ],
          ),
        ),
      ],
    );
  }

  String _peerDisplayName(AppCallSignal signal, {required bool incoming}) {
    if (incoming) return signal.senderName;
    final friend = GlobalUtil().getFriendInfoByUserName(signal.receiverId);
    return friend.remarks?.trim().isNotEmpty == true
        ? friend.remarks!.trim()
        : friend.nickName?.trim().isNotEmpty == true
        ? friend.nickName!.trim()
        : signal.receiverId;
  }
}

class _CallAvatar extends StatelessWidget {
  const _CallAvatar({
    required this.signal,
    required this.incoming,
    required this.title,
    required this.spec,
  });

  final AppCallSignal signal;
  final bool incoming;
  final String title;
  final ShopSuiteSpec spec;

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (signal.isGroup) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [spec.accentLight, spec.deep],
          ),
        ),
        child: const Center(
          child: Icon(Icons.groups_rounded, color: Colors.white, size: 54),
        ),
      );
    } else {
      final userId = incoming ? signal.senderId : signal.receiverId;
      final initial = title.trim().isEmpty ? '?' : title.trim().characters.first;
      content = Image(
        image: AppImageCache.provider(
          GlobalUtil().getImageURL(userId, 'head.jpg'),
        ),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [spec.accentLight, spec.deep],
            ),
          ),
          child: Center(
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 42,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: spec.highlight.withValues(alpha: 0.14),
        border: Border.all(
          color: spec.highlight.withValues(alpha: 0.42),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: spec.accentLight.withValues(alpha: 0.42),
            blurRadius: 28,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Container(
        width: 108,
        height: 108,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: spec.highlight.withValues(alpha: 0.78),
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}

class _RoundCallAction extends StatelessWidget {
  const _RoundCallAction({
    required this.label,
    required this.icon,
    required this.colors,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final List<Color> colors;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkResponse(
          onTap: onTap,
          radius: 42,
          child: Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              boxShadow: [
                BoxShadow(
                  color: colors.first.withValues(alpha: 0.46),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Icon(icon, size: 34, color: Colors.white),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
