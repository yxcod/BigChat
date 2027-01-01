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
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import '../../core/network/large_transfer.dart' show transferAccountKey;
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../shared/widgets/top_aligned_reversed_list.dart';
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
  return n.isEmpty ? user : n;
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
  final a = p.accentIcon;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .34),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(a, Colors.white, .31)!,
          a,
          Color.lerp(a, Colors.black, .25)!,
        ],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: .44)),
      boxShadow: [
        BoxShadow(
          color: a.withValues(alpha: .21),
          blurRadius: 12,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Icon(
      icon,
      color: ThemeData.estimateBrightnessForColor(a) == Brightness.light
          ? Colors.black87
          : Colors.white,
      size: size * .56,
    ),
  );
}

Widget _panel(
  BuildContext c,
  Widget child, {
  bool highlight = false,
  EdgeInsets padding = const EdgeInsets.all(14),
}) {
  final p = JadeGlassPalette.of(c);
  return Container(
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(21),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(
            p.accentIcon.withValues(alpha: highlight ? .16 : .035),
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
          blurRadius: 12,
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
    final ended = flash.ended(room);
    final formal = room['state'] == 'formal';
    final tag = flash.label(room);
    final owner = flash.owner;
    final count = room['unread'] ?? 0;
    final tile = InkWell(
      onTap: () => _open(context, id),
      borderRadius: BorderRadius.circular(21),
      child: _panel(
        context,
        Row(
          children: [
            _badge(
              context,
              ended
                  ? Icons.history_rounded
                  : formal
                  ? Icons.groups_rounded
                  : Icons.bolt_rounded,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room['name'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    (room['mentioned'] == true && !ended ? '[有人@我] ' : '') +
                        (room['last'] ?? (ended ? '仅可浏览本机记录' : '点击进入群聊')),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: p.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  tag,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ended ? p.textSecondary : p.accentIcon,
                  ),
                ),
                if (room['mute'] == true && !ended)
                  Icon(
                    Icons.notifications_off_outlined,
                    color: p.textSecondary,
                    size: 16,
                  )
                else if (count > 0 && !ended)
                  Badge(label: Text('$count'))
                else if (ended)
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: p.textSecondary,
                  ),
              ],
            ),
          ],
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
