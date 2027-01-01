import 'dart:ui' as ui;
import 'package:video_thumbnail/video_thumbnail.dart' as thumbnail;
import 'vault_crypto.dart';
import 'package:local_auth/local_auth.dart';
import 'dart:typed_data' show BytesBuilder;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:cryptography/cryptography.dart' as secure;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/gestures.dart' show EagerGestureRecognizer;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/config/app_config.dart';
import '../../core/media/chat_file.dart';
import '../../core/media/video_segments.dart';
import '../../core/media/video_thumbnail_cache.dart';
import '../../core/network/large_transfer.dart';
import '../../shared/widgets/app_video_player.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../utils/gloabl.dart';
import '../../utils/http.dart';
import '../../utils/storageUtil.dart';
import '../documents/document_source.dart';
import '../documents/preview.dart';
import '../documents/reader.dart';
import '../games/invite_picker.dart';
import '../plans/plans.dart' show pickDriveAudience;
import '../privacy/application/privacy_settings_service.dart';
import '../../app/theme/app_effects_controller.dart';
import '../star_shop/skin.dart';
import '../star_shop/themed_icons.dart';
import '../../utils/GlobalNavigatorKey.dart';
import '../../utils/WebSocketManager.dart';
import '../../core/notifications/push_notification_service.dart';
part 'drive_lock.dart';
part 'notice.dart';
part 'guide_art.dart';
part 'vault.dart';
part 'vault_pair.dart';
part 'capacity_shop.dart';
part 'tasks.dart';
part 'browser.dart';
part 'sharing.dart';

typedef Data = Map<String, dynamic>;
String get _me => GlobalUtil().userName ?? '';
String hashKey(String s) => sha256.convert(utf8.encode(s)).toString();
String _key(String owner) =>
    'drive.v1.${hashKey('${AppConfig.driveStorageOrigin}/$owner')}';
String sizeText(int n) {
  for (final (d, u) in [(1073741824, 'GB'), (1048576, 'MB'), (1024, 'KB')]) {
    if (n >= d) return '${(n / d).toStringAsFixed(n % d == 0 ? 0 : 2)} $u';
  }
  return '$n B';
}

String date(int n) => DateFormat(
  'yyyy-MM-dd HH:mm',
).format(DateTime.fromMillisecondsSinceEpoch(n));
String driveType(String name) {
  final ext = extension(name);
  if (const {
    'jpeg',
    'jpg',
    'png',
    'bmp',
    'gif',
    'webp',
    'heic',
    'heif',
    'avif',
  }.contains(ext)) {
    return '照片';
  }
  if (const {'mp4', 'mov', 'm4v', 'webm', 'mkv', 'avi', '3gp'}.contains(ext)) {
    return '视频';
  }
  if (ext == 'pdf' || officeTypes.contains(ext) || textTypes.contains(ext)) {
    return '文档';
  }
  return '其他';
}

final _driveUuidPattern = RegExp(
  r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
  caseSensitive: false,
);
final _driveAutoPrefixPattern = RegExp(
  r'^(?:image_picker|file_picker|scaled_|trim\.|phasset|tmp_|temp_|picker_|cached_|wx_camera|mmexport|screen_?recording|rp_?replay|capturedvideo)',
  caseSensitive: false,
);
final _driveCameraNoisePattern = RegExp(
  r'^(?:img|vid|pxl|dji|mvimg|dcim|photo|video|movie|clip)[-_ ]?[0-9a-f_-]{8,}$',
  caseSensitive: false,
);
final _driveRandomHexOrDigitsPattern = RegExp(
  r'^[0-9a-f_-]{14,}$',
  caseSensitive: false,
);

/// Produces a short, clean default name for Private Cloud Drive uploads:
/// - Replaces noisy system/camera/picker UUID filenames (such as iOS
///   `image_picker_<UUID>.MOV` or `trim.<UUID>.MOV`) with a concise Chinese
///   timestamp name like `视频_1229_173805.mov`.
/// - Trims overly long custom filenames to [maxStemChars] characters while
///   always preserving the file extension.
/// - Leaves already-short user filenames unchanged.
String driveDefaultUploadName(
  String rawName, {
  DateTime? now,
  int maxStemChars = 16,
}) {
  final safe = chatFileExportName(rawName, fallback: '文件');
  final dot = safe.lastIndexOf('.');
  final hasExt = dot > 0 && dot < safe.length - 1;
  final rawExt = hasExt ? safe.substring(dot + 1) : '';
  final validExt = RegExp(r'^[a-zA-Z0-9]{1,10}$').hasMatch(rawExt);
  final ext = validExt ? '.${rawExt.toLowerCase()}' : '';
  var stem = validExt ? safe.substring(0, dot).trim() : safe.trim();

  final isSystemNoise =
      stem.isEmpty ||
      _driveUuidPattern.hasMatch(stem) ||
      _driveAutoPrefixPattern.hasMatch(stem) ||
      _driveCameraNoisePattern.hasMatch(stem) ||
      _driveRandomHexOrDigitsPattern.hasMatch(stem);

  if (isSystemNoise) {
    final kind = driveType(safe);
    final prefix = switch (kind) {
      '照片' => '照片',
      '视频' => '视频',
      '文档' => '文档',
      _ => '文件',
    };
    final ts = DateFormat('MMdd_HHmmss').format(now ?? DateTime.now());
    return '${prefix}_$ts$ext';
  }

  final runes = stem.runes.toList(growable: false);
  if (runes.length > maxStemChars) {
    stem = String.fromCharCodes(runes.take(maxStemChars))
        .replaceAll(RegExp(r'[\s._-]+$'), '')
        .trim();
    if (stem.isEmpty) {
      stem = String.fromCharCodes(runes.take(maxStemChars));
    }
  }
  return '$stem$ext';
}

/// Ensures [candidate] does not collide with [existingLower] (case-insensitive)
/// by appending `_2`, `_3`, ... before the file extension.
String driveDeduplicateName(String candidate, Set<String> existingLower) {
  if (existingLower.add(candidate.toLowerCase())) return candidate;
  final dot = candidate.lastIndexOf('.');
  final hasExt = dot > 0 && dot < candidate.length - 1;
  final stem = hasExt ? candidate.substring(0, dot) : candidate;
  final ext = hasExt ? candidate.substring(dot) : '';
  var n = 2;
  while (true) {
    final next = '${stem}_$n$ext';
    if (existingLower.add(next.toLowerCase())) return next;
    n++;
  }
}

class DriveItem {
  final Data data;
  DriveItem(this.data);
  String get id => data['id'];
  String get name => data['name'];
  String get parent => data['parent'];
  String get state => data['state'];
  bool get star => data['star'] == true;
  int get bytes => data['bytes'];
  int get created => data['created'];
  String get type => data['folder'] == true ? '文件夹' : driveType(name);
  bool get folder => type == '文件夹';
  String url({String? token, bool thumb = false}) =>
      Uri.parse(AppConfig.apiBaseUrl)
          .replace(
            path: '/api/drive/download',
            queryParameters: {
              'id': id,
              if (token != null) 'share': token,
              if (thumb) ...{'thumb': '1', 'side': '480'},
            },
          )
          .toString();
}

String errorText(Object e) => e is _DriveLocked
    ? '请重新进入私人云盘解锁'
    : e is TransferFailure
    ? e.message
    : e is FileSystemException
    ? '无法访问本机文件，请检查空间或重新选择文件'
    : e is DioException && e.response?.statusCode == 507
    ? '服务器空间不足发送失败'
    : '操作未完成，请检查网络或稍后重试';
@visibleForTesting
Future<Data> Function(Data)? driveOverride;
bool get hasDriveRequestOverride => driveOverride != null;
Future<Data> _requestDrive(String owner, String op, [Data data = const {}]) async {
  if (owner.isEmpty || owner != _me) throw const TransferFailure('请重新登录');
  final hook = driveOverride;
  if (hook != null) return hook({'op': op, ...data});
  final response = await HttpUtil().post(
    '/api/drive',
    data: {'op': op, ...data},
    options: Options(extra: {transferAccountKey: owner}),
  );
  if (owner != _me) throw const TransferFailure('账号已切换');
  final r = Data.from(response.data);
  return r;
}

Future<Data> callDrive(String owner, String op, [Data data = const {}]) async {
  final r = await _requestDrive(owner, op, data);
  if (r['code'] == 423) throw const _DriveLocked();
  if (r['code'] != 100) {
    throw TransferFailure(switch (r['code']) {
      403 || 404 || 410 => '文件或分享已失效，或无访问权限',
      409 => '请检查重名、目录层级或文件状态。仅可删除空文件夹，含回收站中的文件也需先处理。',
      452 => '云盘剩余空间不足，请清理回收站或取消待上传任务',
      453 => '云盘文件数量已达上限',
      400 => '请检查文件名及填写内容',
      _ => '云盘服务暂不可用，请稍后重试',
    });
  }
  return r;
}

/// Loads on-shelf cloud drive capacity expansion packs for Star Shell Mall.
/// Uses `mallCapacityShop` (no private-drive gesture lock required) and falls
/// back to legacy `capacityShop` on older servers returning `400`.
Future<Data> loadMallDriveCapacity(String owner) async {
  var r = await _requestDrive(owner, 'mallCapacityShop');
  if (r['code'] == 400) {
    r = await _requestDrive(owner, 'capacityShop');
  }
  return r;
}

/// Purchases a cloud drive capacity expansion pack directly from Star Shell Mall.
/// Preserves optimistic concurrency (`beforeGB`, `revision`) and idempotency (`request`).
Future<Data> buyMallDriveCapacity(
  String owner, {
  required int sku,
  required int revision,
  required int beforeGB,
  String? request,
}) async {
  final payload = <String, dynamic>{
    'sku': sku,
    'revision': revision,
    'beforeGB': beforeGB,
    'request': request ?? DriveQueue.requestId(),
  };
  var r = await _requestDrive(owner, 'mallCapacityBuy', payload);
  if (r['code'] == 400) {
    r = await _requestDrive(owner, 'capacityBuy', payload);
  }
  return r;
}

Future<List<Data>> pages(
  String owner,
  String op,
  Data params, {
  void Function(int, int)? usage,
}) async {
  final result = <Data>[];
  String? after;
  do {
    final r = await callDrive(owner, op, {
      ...params,
      if (after != null) 'after': after,
    });
    if (after == null) usage?.call(r['used'], r['quota'] as int? ?? driveQuota);
    result.addAll((r['items'] as List).cast<Data>());
    after = r['after'];
  } while (after != null);
  return result;
}

void tip(BuildContext c, String msg) {
  if (c.mounted) {
    ScaffoldMessenger.of(c)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }
}

Future<T?> push<T>(BuildContext c, Widget child) =>
    Navigator.push<T>(c, MaterialPageRoute(builder: (_) => child));
Future<bool> confirm(
  BuildContext c,
  String text,
  String body, {
  bool danger = false,
}) async =>
    await showAppDialog<bool>(
      context: c,
      builder: (ctx) => AppDialog(
        title: Text(text),
        content: Text(body),
        actions: [
          AppModalAction(
            secondary: true,
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: danger,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认'),
          ),
        ],
      ),
    ) ??
    false;
Widget _driveIconBadge(
  BuildContext c,
  IconData icon, {
  Color? color,
  ShopThemedIconKind? themedKind,
  double size = 36,
  double iconSize = 18,
}) {
  final skin = ShopSkin.of(c);
  final dark = Theme.of(c).brightness == Brightness.dark;
  final accent = color ?? skin.spec.accent(dark);
  final hi = skin.spec.highlight;
  final isPaid = skin.suite > 0 && color == null;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.34),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isPaid
            ? [
                accent.withValues(alpha: dark ? 0.30 : 0.18),
                hi.withValues(alpha: dark ? 0.18 : 0.26),
              ]
            : [
                accent.withValues(alpha: dark ? 0.24 : 0.13),
                accent.withValues(alpha: dark ? 0.12 : 0.06),
              ],
      ),
      border: Border.all(
        color: (isPaid ? hi : accent).withValues(alpha: dark ? 0.42 : 0.32),
        width: 1.0,
      ),
      boxShadow: isPaid
          ? [
              BoxShadow(
                color: accent.withValues(alpha: dark ? 0.22 : 0.12),
                blurRadius: 7,
                offset: const Offset(0, 2),
              ),
            ]
          : null,
    ),
    child: Center(
      child: themedKind != null
          ? ShopThemedIcon(
              kind: themedKind,
              fallback: icon,
              size: iconSize,
              color: accent,
            )
          : Icon(icon, size: iconSize, color: accent),
    ),
  );
}

Widget _drivePill(
  BuildContext c,
  String label,
  VoidCallback? onTap, {
  IconData? icon,
  bool danger = false,
  bool selected = false,
}) {
  final p = JadeGlassPalette.of(c);
  final skin = ShopSkin.of(c);
  final dark = p.isDark;
  final accent = danger ? p.dangerFg : skin.spec.accent(dark);
  final hi = skin.spec.highlight;
  return Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: selected && !danger
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: skin.suite > 0
                      ? [
                          accent.withValues(alpha: dark ? 0.38 : 0.20),
                          hi.withValues(alpha: dark ? 0.22 : 0.28),
                        ]
                      : [p.tealTileBg, p.tealTileBg.withValues(alpha: 0.78)],
                )
              : null,
          color: selected && !danger
              ? null
              : danger
              ? p.dangerTileBg
              : Color.alphaBlend(
                  accent.withValues(alpha: dark ? 0.14 : 0.08),
                  p.glassCardBg,
                ),
          border: Border.all(
            color: (selected && skin.suite > 0 && !danger ? hi : accent)
                .withValues(alpha: selected ? (dark ? 0.52 : 0.45) : 0.24),
            width: selected ? 1.15 : 0.9,
          ),
          boxShadow: selected && skin.suite > 0 && !danger
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: dark ? 0.24 : 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected || danger ? accent : p.textPrimary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _driveCircleBtn(
  BuildContext c,
  IconData icon,
  VoidCallback? onTap, {
  String? tooltip,
  bool danger = false,
  bool primary = false,
  ShopThemedIconKind? themedKind,
  double size = 36,
}) {
  final p = JadeGlassPalette.of(c);
  final skin = ShopSkin.of(c);
  final dark = p.isDark;
  final fg = primary
      ? Colors.white
      : danger
      ? p.dangerFg
      : skin.spec.accent(dark);
  return Tooltip(
    message: tooltip ?? '',
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(size * 0.38),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.38),
            gradient: primary
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: skin.spec.balanceGradient,
                  )
                : null,
            color: primary
                ? null
                : danger
                ? p.dangerTileBg
                : Color.alphaBlend(
                    fg.withValues(alpha: dark ? 0.18 : 0.10),
                    p.glassCardBg,
                  ),
            border: Border.all(
              color: primary
                  ? (skin.suite > 0
                        ? skin.spec.highlight.withValues(alpha: 0.62)
                        : Colors.white.withValues(alpha: 0.30))
                  : fg.withValues(alpha: dark ? 0.34 : 0.22),
              width: 1,
            ),
            boxShadow: primary
                ? [
                    BoxShadow(
                      color: skin.spec.balanceGradient.last.withValues(
                        alpha: 0.34,
                      ),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: themedKind != null
                ? ShopThemedIcon(
                    kind: themedKind,
                    fallback: icon,
                    size: size * 0.52,
                    color: fg,
                    onSolidBackground: primary,
                  )
                : Icon(icon, size: size * 0.52, color: fg),
          ),
        ),
      ),
    ),
  );
}

InputDecoration _driveInputDecoration(
  BuildContext c, {
  String? hint,
  String? label,
  IconData? icon,
}) {
  final p = JadeGlassPalette.of(c);
  final skin = ShopSkin.of(c);
  final dark = p.isDark;
  final accent = skin.spec.accent(dark);
  final fill = dark
      ? Color.alphaBlend(accent.withValues(alpha: 0.08), p.glassCardBg)
      : Color.alphaBlend(
          skin.spec.lightBg.withValues(alpha: 0.55),
          Colors.white.withValues(alpha: 0.86),
        );
  final idleBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(15),
    borderSide: BorderSide(
      color: skin.suite > 0
          ? accent.withValues(alpha: dark ? 0.30 : 0.22)
          : p.glassCardBorder,
      width: 1,
    ),
  );
  final focusBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(15),
    borderSide: BorderSide(color: accent, width: 1.6),
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: fill,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    hintStyle: TextStyle(
      color: p.textSecondary.withValues(alpha: 0.72),
      fontSize: 14,
    ),
    prefixIcon: icon == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(left: 10, right: 6),
            child: _driveIconBadge(c, icon, size: 30, iconSize: 16),
          ),
    prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 38),
    border: idleBorder,
    enabledBorder: idleBorder,
    focusedBorder: focusBorder,
  );
}

Future<String?> choose(
  BuildContext c,
  String title,
  List<(String, IconData, String)> items, {
  String? subtitle,
}) => showAppSheet<String>(
  context: c,
  builder: (ctx) {
    final p = JadeGlassPalette.of(ctx);
    final skin = ShopSkin.of(ctx);
    final dark = p.isDark;
    return AppSheet(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (skin.suite > 0) ...[
                const SizedBox(width: 8),
                Charm(skin.suite, size: 16),
              ],
            ],
          ),
          if (subtitle != null && subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: p.textSecondary,
              ),
            ),
          ],
        ],
      ),
      list: SliverList.builder(
        itemCount: items.length,
        itemBuilder: (_, i) {
          final (key, icon, label) = items[i];
          final isDanger = key == 'trash' || key == 'purge' || key == 'forget';
          final isStar = key == 'star';
          final accent = isDanger
              ? p.dangerFg
              : isStar
              ? const Color(0xFFD97706)
              : skin.spec.accent(dark);
          final themedKind = switch (key) {
            'send' => ShopThemedIconKind.send,
            'limit' => ShopThemedIconKind.settings,
            _ => null,
          };
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pop(ctx, key),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDanger
                          ? [
                              p.dangerTileBg.withValues(alpha: 0.92),
                              p.dangerTileBg.withValues(alpha: 0.56),
                            ]
                          : [
                              Color.alphaBlend(
                                accent.withValues(alpha: dark ? 0.14 : 0.06),
                                p.glassCardBg,
                              ),
                              Color.alphaBlend(
                                skin.spec.highlight.withValues(
                                  alpha: dark ? 0.08 : 0.10,
                                ),
                                p.glassCardBg,
                              ),
                            ],
                    ),
                    border: Border.all(
                      color: isDanger
                          ? p.dangerFg.withValues(alpha: dark ? 0.36 : 0.24)
                          : (skin.suite > 0 ? skin.spec.highlight : accent)
                                .withValues(alpha: dark ? 0.30 : 0.26),
                      width: 0.95,
                    ),
                  ),
                  child: Row(
                    children: [
                      _driveIconBadge(
                        ctx,
                        icon,
                        color: isDanger || isStar ? accent : null,
                        themedKind: themedKind,
                        size: 36,
                        iconSize: 18,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isDanger ? p.dangerFg : p.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 19,
                        color: isDanger
                            ? p.dangerFg.withValues(alpha: 0.72)
                            : p.textSecondary.withValues(alpha: 0.75),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  },
);

Future<String?> inputName(
  BuildContext c,
  String title, [
  String initial = '',
]) async {
  var text = initial;
  return showAppSheet<String>(
    context: c,
    builder: (ctx) => AppSheet(
      title: Text(title),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        maxLength: 80,
        decoration: _driveInputDecoration(
          ctx,
          hint: '请输入名称',
          icon: Icons.drive_file_rename_outline_rounded,
        ),
        onChanged: (v) => text = v,
        onFieldSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        AppModalAction(
          secondary: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('取消'),
        ),
        AppModalAction(
          onPressed: () => Navigator.pop(ctx, text.trim()),
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

const gap = SizedBox(height: 14);
Widget line(String title, [Widget? trailing]) => Builder(
  builder: (c) {
    final skin = ShopSkin.of(c);
    final dark = Theme.of(c).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [skin.spec.accent(dark), skin.spec.highlight],
              ),
              boxShadow: skin.suite > 0
                  ? [
                      BoxShadow(
                        color: skin.spec.accent(dark).withValues(alpha: 0.42),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  },
);
const symbols = {
  '文件夹': Icons.folder_rounded,
  '照片': Icons.image_outlined,
  '视频': Icons.play_circle_outline,
  '文档': Icons.description_outlined,
  '其他': Icons.inventory_2_outlined,
  '收藏': Icons.star_border_rounded,
};
const tints = {
  '文件夹': Color(0xffeda739),
  '照片': Color(0xff12a686),
  '视频': Color(0xff4385e9),
  '文档': Color(0xffe48c38),
  '其他': Color(0xff9368da),
  '收藏': Color(0xffe56961),
};
Widget gem(String type) {
  final color = tints[type]!;
  return Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(15),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(color, Colors.white, .38)!, color],
      ),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.45),
        width: 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: .24),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Icon(symbols[type], color: Colors.white, size: 22),
  );
}

class DriveBanner extends StatelessWidget {
  final int quota;
  final int? used;
  final VoidCallback onTap;
  const DriveBanner({super.key, this.used, this.quota = driveQuota, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final shopSkin = ShopSkin.of(context);
    final skin = shopSkin.spec;
    final dark = p.isDark;
    final accent = skin.accent(dark);
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(19, 18, 18, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  accent.withValues(alpha: dark ? .20 : .10),
                  p.glassCardBg,
                ),
                Color.alphaBlend(
                  skin.highlight.withValues(alpha: dark ? .18 : .30),
                  p.glassCardBg,
                ),
              ],
            ),
            border: Border.all(
              color: (shopSkin.suite > 0 ? skin.highlight : accent).withValues(
                alpha: dark ? 0.36 : 0.42,
              ),
              width: 1.05,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: dark ? 0.22 : 0.12),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.5,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: dark ? 0.22 : 0.11),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: accent.withValues(alpha: dark ? 0.36 : 0.22),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.lock_outline, size: 13.5, color: accent),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '默认仅自己可见',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      used == null ? '私人云盘' : sizeText(used!),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (used != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: LinearProgressIndicator(
                          value: (used! / quota).clamp(0, 1),
                          color: accent,
                          backgroundColor: accent.withValues(alpha: .15),
                          borderRadius: BorderRadius.circular(6),
                          minHeight: 6.5,
                        ),
                      ),
                    Text(
                      used == null ? '照片、视频和文件  ›' : '共 ${sizeText(quota)} · 管理空间  ›',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: MediaQuery.sizeOf(context).width < 350 ? 75 : 104,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      height: 85,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            accent.withValues(alpha: .36),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    const FittedBox(
                      child: Icon(
                        Icons.cloud_rounded,
                        size: 100,
                        color: Colors.white,
                        shadows: [
                          Shadow(
                            color: Color(0x30056352),
                            offset: Offset(2, 6),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 3,
                      right: 3,
                      child: Icon(
                        Icons.verified_user_rounded,
                        size: 45,
                        color: accent,
                      ),
                    ),
                    Positioned(
                      top: 5,
                      right: 3,
                      child: shopSkin.suite > 0
                          ? Charm(shopSkin.suite, size: 17)
                          : Icon(
                              Icons.auto_awesome,
                              size: 18,
                              color: skin.highlight,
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
}
