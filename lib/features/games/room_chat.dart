import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/cache/app_image_cache.dart';
import '../../utils/gloabl.dart';
import 'game_room.dart';
import 'game_session.dart';

const _cream = Color(0xffffedcd);
const _muted = Color(0xffc0cdbf);
const _jade = Color(0xff28483c);

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar(this.user, {super.key});
  final String user;

  @override
  Widget build(BuildContext context) {
    final player = GameSession.current.profile(user);
    final fallback = CircleAvatar(
      radius: 18,
      backgroundColor: const Color(0xffdbc396),
      child: Text(
        player.name.characters.first,
        style: const TextStyle(
          color: Color(0xff18362a),
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    var url = player.avatar;
    if (url.isEmpty) return fallback;
    if (!url.startsWith('https://') && !url.startsWith('http://')) {
      if (GlobalUtil().token == null) return fallback;
      url = GlobalUtil().getImageURL(user, url);
    }
    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: url,
        cacheManager: AppImageCache.manager,
        cacheKey: AppImageCache.cacheKey(url),
        width: 36,
        height: 36,
        fit: BoxFit.cover,
        placeholder: (_, _) => fallback,
        errorWidget: (_, _, _) => fallback,
      ),
    );
  }
}

class OpponentStrip extends StatelessWidget {
  const OpponentStrip({required this.room, required this.onChat, super.key});
  final GameRoom room;
  final VoidCallback onChat;
  @override
  Widget build(BuildContext context) {
    final s = GameSession.current;
    if (room.invite.game.id == 'mahjong') {
      final preview = s.preview;
      final left = room.departed;
      final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
      Widget portrait(String user) => wide
          ? SizedBox.square(
              dimension: 26,
              child: FittedBox(child: PlayerAvatar(user)),
            )
          : PlayerAvatar(user);
      return Material(
        color: _jade,
        child: InkWell(
          onTap: onChat,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
            child: Row(
              children: [
                if (left != null || preview != null) ...[
                  portrait(left ?? preview!['user']),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      left != null
                          ? '${s.profile(left).name} 已离开牌桌'
                          : '${s.profile(preview!["user"]).name}　${preview["text"]}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _cream),
                    ),
                  ),
                ] else
                  for (var i = 0; i < room.players.length; i++)
                    if (room.players[i]['user'] != s.owner)
                      Expanded(
                        child: Row(
                          children: [
                            portrait(room.players[i]['user']),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                '${"东南西北"[i]}家${wide ? '  ·  ' : '\n'}${s.profile(room.players[i]["user"]).name}',
                                maxLines: wide ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _cream,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ],
            ),
          ),
        ),
      );
    }
    final seat = room.players.indexWhere((p) => p['user'] != s.owner);
    if (seat < 0) return const SizedBox.shrink();
    final user = room.players[seat]['user'] as String;
    final color = room.invite.game.id == 'xiangqi'
        ? (seat == 0 ? '红方' : '黑方')
        : (seat == 0 ? '黑方' : '白方');
    final message = s.preview;
    final left =
        room.closed && (room.departed == null || room.departed == user);
    return Material(
      color: const Color(0xff18372c),
      child: InkWell(
        onTap: onChat,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              PlayerAvatar(user),
              const SizedBox(width: 9),
              Flexible(
                flex: message == null ? 3 : 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.profile(user).name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _cream,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      color,
                      style: const TextStyle(fontSize: 11, color: _muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (left)
                const Expanded(
                  flex: 4,
                  child: Text(
                    '对方已离开棋局',
                    textAlign: TextAlign.end,
                    style: TextStyle(color: _cream, fontSize: 13),
                  ),
                )
              else if (message != null)
                Expanded(
                  flex: 5,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _Bubble(
                      message['text'],
                      key: ObjectKey(message),
                      preview: true,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(
    this.text, {
    super.key,
    this.mine = false,
    this.preview = false,
  });
  final String text;
  final bool mine, preview;
  @override
  Widget build(BuildContext context) {
    const corner = Radius.circular(14), tip = Radius.circular(3);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: preview ? 5 : 9),
      decoration: BoxDecoration(
        color: mine ? const Color(0xffdfc599) : const Color(0xff34594a),
        borderRadius: BorderRadius.only(
          topLeft: mine ? corner : tip,
          topRight: mine ? tip : corner,
          bottomLeft: corner,
          bottomRight: corner,
        ),
      ),
      child: Text(
        text,
        maxLines: preview ? 2 : null,
        overflow: preview ? TextOverflow.ellipsis : null,
        style: TextStyle(
          color: mine ? const Color(0xff203429) : const Color(0xfff8f3e5),
          fontSize: preview ? 13 : 16,
          height: 1.35,
        ),
      ),
    );
  }
}

class RoomChat extends StatefulWidget {
  const RoomChat({required this.roomId, super.key});
  final String roomId;
  @override
  State<RoomChat> createState() => _RoomChatState();
}

class _RoomChatState extends State<RoomChat> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final s = GameSession.current;

  Future<void> send() async {
    final raw = input.text;
    if (raw.trim().isEmpty || s.room?.id != widget.roomId || s.sending) return;
    if (await s.command('say', {'text': raw.trim()}) && mounted) {
      if (input.text == raw) input.clear();
      if (scroll.hasClients) scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Widget line(GameData entry) {
    final user = entry['user'] as String;
    final mine = user == s.owner;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        textDirection: mine ? TextDirection.rtl : TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PlayerAvatar(user),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              crossAxisAlignment: mine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  s.profile(user).name,
                  style: const TextStyle(color: _muted, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                _Bubble(entry['text'], mine: mine),
              ],
            ),
          ),
          const SizedBox(width: 32),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final wide =
        s.room?.invite.game.id == 'mahjong' &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final composing = wide && keyboard > 0;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * (wide ? .92 : .64),
          child: ListenableBuilder(
            listenable: s,
            builder: (_, _) {
              final room = s.room;
              if (room == null || room.id != widget.roomId) {
                return const SizedBox.shrink();
              }
              return Column(
                children: [
                  if (!composing)
                    Padding(
                      padding: const EdgeInsets.only(left: 18, right: 6),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.forum_outlined,
                            color: _cream,
                            size: 19,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            room.invite.game.id == 'mahjong' ? '牌桌聊天' : '棋局聊天',
                            style: const TextStyle(
                              color: _cream,
                              fontWeight: FontWeight.w600,
                              fontSize: 17,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: room.invite.game.id == 'mahjong'
                                ? '返回牌桌'
                                : '返回棋局',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close, color: _muted),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 1, color: Color(0xff436151)),
                  Expanded(
                    child: room.chat.isEmpty
                        ? const Center(
                            child: Text(
                              '还没有聊天消息',
                              style: TextStyle(color: _muted),
                            ),
                          )
                        : ListView.builder(
                            controller: scroll,
                            reverse: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            itemCount: room.chat.length,
                            itemBuilder: (_, i) =>
                                line(room.chat[room.chat.length - i - 1]),
                          ),
                  ),
                  if (s.notice.isNotEmpty)
                    Text(
                      s.notice,
                      maxLines: composing ? 1 : null,
                      overflow: composing ? TextOverflow.ellipsis : null,
                      style: const TextStyle(color: _cream),
                    ),
                  if (room.readOnly)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        room.closed
                            ? (room.invite.game.id == 'mahjong'
                                  ? '有玩家已离开牌桌'
                                  : '对方已离开棋局')
                            : '本局已结束',
                        style: const TextStyle(color: _muted),
                      ),
                    )
                  else
                    Padding(
                      padding: composing
                          ? const EdgeInsets.symmetric(horizontal: 12)
                          : const EdgeInsets.fromLTRB(14, 8, 10, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: input,
                              maxLength: 240,
                              maxLines: composing ? 1 : 2,
                              minLines: 1,
                              style: const TextStyle(color: _cream),
                              cursorColor: _cream,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => send(),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: _jade,
                                hintText: '说点什么…',
                                hintStyle: const TextStyle(color: _muted),
                                counterText: '',
                                border: OutlineInputBorder(
                                  borderSide: BorderSide.none,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ValueListenableBuilder(
                            valueListenable: input,
                            builder: (_, value, _) => IconButton.filled(
                              tooltip: '发送',
                              style: IconButton.styleFrom(
                                backgroundColor: _cream,
                                foregroundColor: _jade,
                                disabledBackgroundColor: _jade,
                                disabledForegroundColor: _muted,
                              ),
                              onPressed: s.sending || value.text.trim().isEmpty
                                  ? null
                                  : send,
                              icon: const Icon(Icons.send_rounded, size: 21),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
