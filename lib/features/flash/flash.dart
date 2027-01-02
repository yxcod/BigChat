import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as secure;
import 'package:dio/dio.dart' show Options, DioException;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:video_thumbnail/video_thumbnail.dart' as thumbnail;
import '../../core/media/voice_message.dart';
import '../../core/network/large_transfer.dart' show transferAccountKey;
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/chat_background.dart';
import '../../shared/widgets/chat_composer_panel.dart';
import '../../shared/widgets/chat_composer_toolbar.dart';
import '../../shared/widgets/chat_time_separator.dart';
import '../../shared/widgets/hold_to_record_field.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/top_aligned_reversed_list.dart';
import '../../shared/widgets/user_avatar.dart';
import '../star_shop/skin.dart';
import '../../utils/gloabl.dart';
import '../../utils/http.dart';
part 'store.dart';
part 'create.dart';
part 'room.dart';

typedef FlashData = Map<String, dynamic>;
String get _me => GlobalUtil().userName ?? '';
int get _clock => DateTime.now().millisecondsSinceEpoch;
String _hash(String value) => sha256.convert(utf8.encode(value)).toString();
String _nonce() => List.generate(
  16,
  (_) => _rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
final _rng = Random.secure();
String _time(int t) =>
    DateFormat('MM月dd日 HH:mm').format(DateTime.fromMillisecondsSinceEpoch(t));
String _remaining(int deadline) {
  final n = max(0, (deadline - flash.now) ~/ 1000);
  return [
    n ~/ 3600,
    n ~/ 60 % 60,
    n % 60,
  ].map((i) => i.toString().padLeft(2, '0')).join(':');
}

String _name(FlashData room, String user) {
  final n = room['members']?[user]?['name']?.toString() ?? '';
  if (n.isNotEmpty) return n;
  if (user == _me) {
    final meName = GlobalUtil().userInfoModel.nickName?.trim() ?? '';
    if (meName.isNotEmpty) return meName;
  }
  final friends = GlobalUtil().userInfoModel.friendListData ?? const [];
  for (final f in friends) {
    if (f.userName == user) {
      final remark = f.remarks?.trim() ?? '';
      if (remark.isNotEmpty) return remark;
      final nick = f.nickName?.trim() ?? '';
      if (nick.isNotEmpty) return nick;
    }
  }
  return user;
}

String _memberAvatarFile(FlashData room, String user) {
  final direct = room['members']?[user]?['avatar']?.toString().trim() ?? '';
  if (direct.isNotEmpty) return direct;
  if (user == _me) {
    final selfAvatar = GlobalUtil().userInfoModel.avatar?.trim() ?? '';
    if (selfAvatar.isNotEmpty) return selfAvatar;
  }
  final friends = GlobalUtil().userInfoModel.friendListData ?? const [];
  for (final f in friends) {
    if (f.userName == user) {
      final av = f.avatar?.trim() ?? '';
      if (av.isNotEmpty) return av;
    }
  }
  return '';
}

String _avatarUrl(FlashData room, String user) {
  final file = _memberAvatarFile(room, user);
  return file.isEmpty ? '' : GlobalUtil().getImageURL(user, file);
}

String _flashTimeLabel(int at) {
  final dt = DateTime.fromMillisecondsSinceEpoch(at);
  final nowDt = DateTime.fromMillisecondsSinceEpoch(flash.now);
  final sameDay =
      dt.year == nowDt.year && dt.month == nowDt.month && dt.day == nowDt.day;
  if (sameDay) return DateFormat('HH:mm').format(dt);
  final yesterday = nowDt.subtract(const Duration(days: 1));
  if (dt.year == yesterday.year &&
      dt.month == yesterday.month &&
      dt.day == yesterday.day) {
    return '昨天 ${DateFormat('HH:mm').format(dt)}';
  }
  if (dt.year == nowDt.year) return DateFormat('MM月dd日 HH:mm').format(dt);
  return DateFormat('yyyy年MM月dd日 HH:mm').format(dt);
}

bool _shouldShowFlashTime(int currentAt, int? previousAt) {
  if (previousAt == null) return true;
  final c = DateTime.fromMillisecondsSinceEpoch(currentAt);
  final p = DateTime.fromMillisecondsSinceEpoch(previousAt);
  final changedDay = c.year != p.year || c.month != p.month || c.day != p.day;
  return changedDay || c.difference(p).abs() >= const Duration(minutes: 5);
}

String _formatBytes(num rawBytes) {
  final b = rawBytes.toInt();
  if (b >= 1048576) return '${(b / 1048576).toStringAsFixed(1)} MB';
  return '${max(1, (b / 1024).ceil())} KB';
}

void _toast(BuildContext c, Object error) {
  if (!c.mounted) return;
  ScaffoldMessenger.maybeOf(c)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(error is String ? error : '操作失败，请检查网络、权限和本机存储')),
    );
}

Future<bool> _confirm(
  BuildContext c,
  String title,
  String body,
  String ok, {
  bool danger = false,
}) async =>
    await showAppDialog<bool>(
      context: c,
      builder: (ctx) => AppDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(ctx, false),
            secondary: true,
            child: const Text('取消'),
          ),
          AppModalAction(
            onPressed: () => Navigator.pop(ctx, true),
            destructive: danger,
            child: Text(ok),
          ),
        ],
      ),
    ) ??
    false;

Widget _badge(BuildContext c, IconData icon, {double size = 48}) {
  final p = JadeGlassPalette.of(c);
  final spec = ShopSkin.of(c).spec;
  final a = spec.accent(p.isDark);
  final end = p.isDark ? spec.accentEndDark : spec.accentEndLight;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .34),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [a, end],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: .44)),
      boxShadow: [
        BoxShadow(
          color: a.withValues(alpha: .26),
          blurRadius: 12,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Icon(
      icon,
      color: p.isDark && ShopSkin.of(c).suite != 0 ? spec.deep : Colors.white,
      size: size * .54,
    ),
  );
}

Widget _panel(
  BuildContext c,
  Widget child, {
  bool highlight = false,
  EdgeInsets padding = const EdgeInsets.all(14),
  double radius = 21,
}) {
  final p = JadeGlassPalette.of(c);
  return Container(
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(
            p.accentIcon.withValues(alpha: highlight ? .15 : .035),
            p.glassCardBg,
          ),
          p.glassCardBg,
        ],
      ),
      border: Border.all(
        color: highlight
            ? p.accentIcon.withValues(alpha: .38)
            : p.glassCardBorder,
      ),
      boxShadow: [
        BoxShadow(
          color: p.glassShadow,
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: child,
  );
}

class FlashTile extends StatefulWidget {
  const FlashTile(this.room, {super.key});
  final FlashData room;
  @override
  State<FlashTile> createState() => _FlashTileState();
}

class _FlashTileState extends State<FlashTile> {
  FlashData get room => widget.room;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(FlashTile old) {
    super.didUpdateWidget(old);
    _schedule();
  }

  void _schedule() {
    timer?.cancel();
    if (!flash.ended(room) && room['state'] != 'formal') {
      timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (flash.ended(room)) {
          t.cancel();
        }
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = room['id'] as int;
    final p = JadeGlassPalette.of(context);
    final spec = ShopSkin.of(context).spec;
    final accent = spec.accent(p.isDark);
    final ended = flash.ended(room);
    final formal = room['state'] == 'formal';
    final live = !ended && room['state'] == 'live';
    final left = (room['expires'] as int? ?? 0) - flash.now;
    final urgent = live && left <= 600000;
    final tag = flash.label(room);
    final owner = flash.owner;
    final count = (room['unread'] as int?) ?? 0;
    final memberCount = (room['members'] as Map?)?.length ?? 0;

    final tile = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _open(context, id),
        borderRadius: BorderRadius.circular(20),
        child: _panel(
          context,
          Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  _badge(
                    context,
                    ended
                        ? Icons.history_rounded
                        : formal
                        ? Icons.groups_rounded
                        : Icons.bolt_rounded,
                    size: 46,
                  ),
                  if (count > 0 && !ended && room['mute'] != true)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5.5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: p.isDark ? spec.darkBg : Colors.white,
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          count > 99 ? '99+' : '$count',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            room['name'],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        if (memberCount > 0 && !ended) ...[
                          const SizedBox(width: 5),
                          Text(
                            '($memberCount)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (room['mentioned'] == true && !ended) ...[
                          Text(
                            '[有人@我] ',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: p.dangerFg,
                            ),
                          ),
                        ],
                        Expanded(
                          child: Text(
                            room['last'] ?? (ended ? '仅可浏览本机记录' : '点击进入闪聊'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: ended
                          ? p.softChipBg
                          : urgent
                          ? p.dangerTileBg
                          : accent.withValues(alpha: p.isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: ended
                            ? p.softChipBorder
                            : urgent
                            ? p.dangerFg.withValues(alpha: 0.35)
                            : accent.withValues(alpha: 0.28),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: ended
                            ? p.textSecondary
                            : urgent
                            ? p.dangerFg
                            : accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  if (room['mute'] == true && !ended)
                    Icon(
                      Icons.notifications_off_outlined,
                      color: p.textSecondary,
                      size: 15,
                    )
                  else if (ended)
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 15,
                      color: p.textSecondary,
                    ),
                ],
              ),
            ],
          ),
          radius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        ),
      ),
    );
    if (!ended) return tile;
    return Dismissible(
      key: ValueKey('flash-$owner-$id'),
      direction: DismissDirection.startToEnd,
      background: _trash(context, Alignment.centerLeft),
      secondaryBackground: _trash(context, Alignment.centerRight),
      confirmDismiss: (_) async {
        if (!await _confirm(
          context,
          '删除闪聊记录？',
          '将永久删除本机「${room['name']}」的聊天记录和已接收附件。服务器没有临时聊天备份，删除后无法恢复。',
          '永久删除',
          danger: true,
        )) {
          return false;
        }
        try {
          if (owner == _me) await flash.erase(id);
        } catch (e) {
          if (context.mounted) _toast(context, e);
        }
        return false;
      },
      child: tile,
    );
  }

  Widget _trash(BuildContext c, Alignment a) => Container(
    alignment: a,
    padding: const EdgeInsets.symmetric(horizontal: 22),
    decoration: BoxDecoration(
      color: JadeGlassPalette.of(c).dangerTileBg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      '删除',
      style: TextStyle(
        color: JadeGlassPalette.of(c).dangerFg,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}

void _open(BuildContext c, int id, {bool replace = false}) {
  final r = flash.rooms[id];
  if (r == null) return;
  if (r['state'] == 'formal') {
    Navigator.pushNamed(
      c,
      '/groupChatDialog',
      arguments: {'groupId': id, 'groupName': r['name']},
    );
    return;
  }
  final route = MaterialPageRoute<void>(builder: (_) => _Room(id, flash.owner));
  if (replace) {
    Navigator.pushReplacement(c, route);
  } else {
    Navigator.push(c, route);
  }
}
