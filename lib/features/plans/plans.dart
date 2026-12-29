import '../drive/drive.dart' show DriveBanner, DrivePage;
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter_baidu_mapapi_map/flutter_baidu_mapapi_map.dart';
import '../location/data/app_location_service.dart';
import 'route_planner.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_baidu_mapapi_base/flutter_baidu_mapapi_base.dart';
import 'package:flutter_baidu_mapapi_search/flutter_baidu_mapapi_search.dart';
import 'package:flutter_baidu_mapapi_utils/flutter_baidu_mapapi_utils.dart';
import '../../utils/storageUtil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show DateFormat;
import '../../api/getGroupInfoAPI.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../utils/gloabl.dart';
import '../../utils/http.dart';
import '../games/invite_picker.dart';
import '../groups/data/group_data_cache.dart';
import '../moments/data/server_moments_repository.dart';
import '../moments/domain/moment.dart';
import '../nearby/data/baidu_poi_search_client.dart';
import '../star_shop/skin.dart';
import '../star_shop/themed_icons.dart';
part 'editor.dart';
part 'detail.dart';
part 'sharing.dart';
part 'route.dart';
part 'live_map.dart';

typedef PlanData = Map<String, dynamic>;
String get _me => GlobalUtil().userName ?? '';
String get _draftKey => 'plan.draft.v1.$_me';
String _date(int ms, [String pattern = 'MM月dd日 HH:mm']) =>
    DateFormat(pattern).format(DateTime.fromMillisecondsSinceEpoch(ms));
List<PlanData> _nodes(PlanData plan) =>
    (plan['nodes'] as List).cast<PlanData>();
int _progress(PlanData plan) =>
    _nodes(plan).where((n) => n['status'] == 'done').length;
String _status(PlanData n) => switch (n['status']) {
  'done' => '已完成',
  'late' => '操作超时',
  'miss' => '未完成',
  _ => '待完成',
};

class _Failure implements Exception {
  final String message;
  const _Failure(this.message);
}

@visibleForTesting
Future<PlanData> Function(PlanData body)? planRequestOverride;
PlanData? _draft() {
  final text = StorageUtil.getString(_draftKey);
  if (text == null) return null;
  try {
    return jsonDecode(text) as PlanData;
  } on FormatException {
    return null;
  }
}

Future<PlanData> _call(String op, [PlanData body = const {}]) async {
  final account = _me;
  if (account.isEmpty) throw const _Failure('请先登录');
  final send = planRequestOverride;
  final request = {...body, 'op': op};
  final data = send == null
      ? PlanData.from((await HttpUtil().post('/api/plan', data: request)).data)
      : await send(request);
  if (account != _me) throw const _Failure('账号已切换');

  if (data['code'] != 100) {
    throw _Failure(switch (data['code']) {
      403 => '暂无权限，请检查好友关系或参与资格',
      404 => '计划不存在或分享已撤回',
      409 => '其他成员更新了计划，请刷新后重试',
      422 => '请检查截止时间，已结束的计划不能延期或加入',
      507 => '服务器空间不足发送失败',
      400 => '请检查填写内容和照片格式',
      _ => '暂时无法连接计划服务，请稍后重试',
    });
  }
  return data;
}

String _error(Object e) => e is _Failure ? e.message : '操作未完成，请检查网络后重试';
void _tip(BuildContext c, String message) {
  if (c.mounted) {
    ScaffoldMessenger.of(c)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

Future<T?> _push<T>(BuildContext c, Widget screen) =>
    Navigator.push<T>(c, MaterialPageRoute(builder: (_) => screen));
Future<void> openPlan(
  BuildContext context,
  String id, {
  NavigatorState? navigator,
  int? station,
}) async {
  await (navigator ?? Navigator.of(context)).push(
    MaterialPageRoute<void>(
      builder: (_) => _Detail(id: id, station: station),
    ),
  );
}

Future<bool> _confirm(
  BuildContext c,
  String title,
  String body,
  String yes, {
  bool danger = false,
}) async =>
    await showAppDialog<bool>(
      context: c,
      builder: (ctx) => AppDialog(
        title: Text(title),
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
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;
JadeGlassPalette _p(BuildContext c) => JadeGlassPalette.of(c);
const _gap = SizedBox(height: 14);

Widget _heading(String title) => Builder(
  builder: (c) {
    final skin = ShopSkin.of(c);
    final dark = Theme.of(c).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 12),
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
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  },
);

Widget _small(BuildContext c, String s) => Text(
  s,
  style: TextStyle(fontSize: 13, height: 1.55, color: _p(c).textSecondary),
);

Widget _card(Widget child) =>
    JadeGlassCard(padding: const EdgeInsets.all(16), child: child);

/// Rounded frosted input decoration with zero raw Material bottom underline.
/// Adapts border glow, fill tint, and prefix icon badge to the active suite.
InputDecoration _inputDecoration(
  BuildContext c, {
  String? label,
  String? hint,
  IconData? icon,
}) {
  final skin = ShopSkin.of(c);
  final p = _p(c);
  final dark = Theme.of(c).brightness == Brightness.dark;
  final accent = skin.spec.accent(dark);
  final fill = dark
      ? Color.alphaBlend(accent.withValues(alpha: 0.08), p.glassCardBg)
      : Color.alphaBlend(
          skin.spec.lightBg.withValues(alpha: 0.52),
          Colors.white.withValues(alpha: 0.82),
        );
  final idleBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(15),
    borderSide: BorderSide(
      color: skin.suite > 0
          ? accent.withValues(alpha: dark ? 0.28 : 0.20)
          : p.glassCardBorder,
      width: 1.0,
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
    labelStyle: TextStyle(
      color: p.textSecondary,
      fontSize: 13.5,
      fontWeight: FontWeight.w500,
    ),
    floatingLabelStyle: TextStyle(
      color: accent,
      fontSize: 13,
      fontWeight: FontWeight.w700,
    ),
    hintStyle: TextStyle(
      color: p.textSecondary.withValues(alpha: 0.68),
      fontSize: 14,
    ),
    prefixIcon: icon == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(left: 10, right: 6),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: dark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: accent.withValues(alpha: dark ? 0.36 : 0.20),
                  width: 0.8,
                ),
              ),
              child: Icon(icon, size: 17, color: accent),
            ),
          ),
    prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 38),
    border: idleBorder,
    enabledBorder: idleBorder,
    focusedBorder: focusBorder,
    errorBorder: idleBorder,
    focusedErrorBorder: focusBorder,
  );
}

/// Suite-styled icon tile badge that harmonizes with both Jade Glass default
/// and every equipped theme suite (ocean, cosmic, sakura, quantum, silver,
/// summer forest, youthful prism, and dynamic packs).
Widget _planIconBadge(
  BuildContext c,
  IconData icon, {
  ShopThemedIconKind? themedKind,
  Color? color,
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
                accent.withValues(alpha: dark ? 0.22 : 0.13),
                accent.withValues(alpha: dark ? 0.12 : 0.06),
              ],
      ),
      border: Border.all(
        color: isPaid
            ? hi.withValues(alpha: dark ? 0.42 : 0.55)
            : accent.withValues(alpha: dark ? 0.28 : 0.18),
        width: 1.0,
      ),
      boxShadow: isPaid
          ? [
              BoxShadow(
                color: accent.withValues(alpha: dark ? 0.26 : 0.14),
                blurRadius: 8,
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

Widget _circleIconBtn(
  BuildContext c,
  IconData icon,
  VoidCallback? tap, {
  String? tooltip,
  bool danger = false,
}) {
  final skin = ShopSkin.of(c);
  final p = _p(c);
  final dark = Theme.of(c).brightness == Brightness.dark;
  final fg = danger ? p.dangerFg : skin.spec.accent(dark);
  final bg = danger
      ? p.dangerTileBg
      : Color.alphaBlend(
          fg.withValues(alpha: dark ? 0.20 : 0.11),
          p.glassCardBg,
        );
  return Tooltip(
    message: tooltip ?? '',
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: fg.withValues(alpha: dark ? 0.34 : 0.22),
              width: 1,
            ),
            boxShadow: skin.suite > 0 && !danger
                ? [
                    BoxShadow(
                      color: fg.withValues(alpha: dark ? 0.24 : 0.12),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Icon(icon, size: 18, color: fg),
        ),
      ),
    ),
  );
}

Widget _actionPill(
  BuildContext c,
  String title,
  IconData icon,
  VoidCallback? tap, {
  bool danger = false,
  bool compact = false,
}) {
  final skin = ShopSkin.of(c);
  final p = _p(c);
  final dark = Theme.of(c).brightness == Brightness.dark;
  final fg = danger ? p.dangerFg : skin.spec.accent(dark);
  final bg = danger
      ? p.dangerTileBg
      : Color.alphaBlend(
          fg.withValues(alpha: dark ? 0.18 : 0.09),
          p.glassCardBg,
        );
  return Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(14),
      child: Opacity(
        opacity: tap == null ? 0.45 : 1.0,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 11 : 14,
            vertical: compact ? 7 : 10,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: (skin.suite > 0 && !danger ? skin.spec.highlight : fg)
                  .withValues(alpha: dark ? 0.35 : 0.28),
              width: 1.0,
            ),
            boxShadow: skin.suite > 0 && !danger
                ? [
                    BoxShadow(
                      color: fg.withValues(alpha: dark ? 0.22 : 0.10),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: compact ? 15 : 17, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: compact ? 12.5 : 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _secondaryButton(
  BuildContext c,
  String title,
  IconData icon,
  VoidCallback? tap, {
  ShopThemedIconKind? themedKind,
}) {
  final skin = ShopSkin.of(c);
  final p = _p(c);
  final dark = Theme.of(c).brightness == Brightness.dark;
  final accent = skin.spec.accent(dark);
  final hi = skin.spec.highlight;
  return Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(17),
      child: Opacity(
        opacity: tap == null ? 0.45 : 1.0,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  accent.withValues(alpha: dark ? 0.18 : 0.08),
                  p.glassCardBg,
                ),
                Color.alphaBlend(
                  hi.withValues(alpha: dark ? 0.10 : 0.14),
                  p.glassCardBg,
                ),
              ],
            ),
            border: Border.all(
              color: (skin.suite > 0 ? hi : accent).withValues(
                alpha: dark ? 0.42 : 0.34,
              ),
              width: 1.15,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: dark ? 0.22 : 0.09),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: dark ? 0.26 : 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Center(
                  child: themedKind != null
                      ? ShopThemedIcon(
                          kind: themedKind,
                          fallback: icon,
                          size: 16,
                          color: accent,
                        )
                      : Icon(icon, size: 16, color: accent),
                ),
              ),
              const SizedBox(width: 9),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: accent,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _statusPill(
  BuildContext c,
  String text,
  Color color, {
  IconData? icon,
}) {
  final dark = Theme.of(c).brightness == Brightness.dark;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: dark ? 0.22 : 0.12),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(
        color: color.withValues(alpha: dark ? 0.40 : 0.26),
        width: 0.9,
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

/// Bespoke subtle surface motif rendered inside primary Plan Map buttons so
/// every theme suite gives the button its own signature tactile identity.
class _PlanButtonOrnamentPainter extends CustomPainter {
  const _PlanButtonOrnamentPainter(this.spec);
  final ShopSuiteSpec spec;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final hi = spec.highlight;

    // Top specular glass highlight edge.
    final shine = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.24),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h * 0.48));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.48), shine);

    switch (spec.ambientMotif) {
      case ShopAmbientMotif.oceanBubbles:
        final p = Paint()
          ..color = hi.withValues(alpha: 0.30)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        canvas.drawCircle(Offset(w - 28, h * 0.34), 7.5, p);
        canvas.drawCircle(Offset(w - 44, h * 0.68), 4.2, p);
        canvas.drawCircle(Offset(26, h * 0.72), 5.0, p);
      case ShopAmbientMotif.cosmicStars:
        final star = Paint()..color = hi.withValues(alpha: 0.42);
        _miniStar(canvas, Offset(w - 26, h * 0.34), 6.2, star);
        _miniStar(canvas, Offset(w - 46, h * 0.68), 3.6, star);
        _miniStar(canvas, Offset(24, h * 0.32), 4.0, star);
      case ShopAmbientMotif.sakuraPetals:
        final petal = Paint()..color = Colors.white.withValues(alpha: 0.22);
        canvas.save();
        canvas.translate(w - 26, h * 0.50);
        canvas.rotate(-0.45);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 14, height: 8),
          petal,
        );
        canvas.restore();
        canvas.drawCircle(Offset(w - 44, h * 0.32), 3.2, petal);
      case ShopAmbientMotif.quantumOrbit:
        final hud = Paint()
          ..color = hi.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4;
        // Tech corner brackets.
        canvas.drawPath(
          Path()
            ..moveTo(10, 16)
            ..lineTo(10, 9)
            ..lineTo(22, 9),
          hud,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w - 22, h - 9)
            ..lineTo(w - 10, h - 9)
            ..lineTo(w - 10, h - 16),
          hud,
        );
      case ShopAmbientMotif.silverAurora:
        final beam = Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0.0),
              Colors.white.withValues(alpha: 0.22),
              Colors.white.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromLTWH(w * 0.55, 0, w * 0.35, h));
        final slash = Path()
          ..moveTo(w * 0.64, 0)
          ..lineTo(w * 0.80, 0)
          ..lineTo(w * 0.70, h)
          ..lineTo(w * 0.54, h)
          ..close();
        canvas.drawPath(slash, beam);
      case ShopAmbientMotif.summerForest:
        final leaf = Paint()..color = hi.withValues(alpha: 0.30);
        canvas.save();
        canvas.translate(w - 26, h * 0.52);
        canvas.rotate(-0.5);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 16, height: 7),
          leaf,
        );
        canvas.restore();
        canvas.drawCircle(
          Offset(w - 42, h * 0.32),
          2.6,
          Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.65),
        );
        canvas.drawCircle(
          Offset(26, h * 0.66),
          2.2,
          Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.55),
        );
      case ShopAmbientMotif.youthfulPrism:
        final wing = Paint()..color = hi.withValues(alpha: 0.34);
        _miniStar(canvas, Offset(w - 24, h * 0.34), 5.6, wing);
        canvas.drawCircle(
          Offset(w - 44, h * 0.68),
          5.0,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.28)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
        _miniStar(canvas, Offset(24, h * 0.66), 4.0, wing);
      case ShopAmbientMotif.none:
        break;
    }
  }

  void _miniStar(Canvas c, Offset o, double r, Paint p) {
    final inn = r * 0.32;
    final path = Path()
      ..moveTo(o.dx, o.dy - r)
      ..lineTo(o.dx + inn, o.dy - inn)
      ..lineTo(o.dx + r, o.dy)
      ..lineTo(o.dx + inn, o.dy + inn)
      ..lineTo(o.dx, o.dy + r)
      ..lineTo(o.dx - inn, o.dy + inn)
      ..lineTo(o.dx - r, o.dy)
      ..lineTo(o.dx - inn, o.dy - inn)
      ..close();
    c.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_PlanButtonOrnamentPainter old) => old.spec.id != spec.id;
}

Widget _button(
  BuildContext c,
  String title,
  IconData icon,
  VoidCallback? tap, {
  ShopThemedIconKind? themedKind,
}) {
  final skin = ShopSkin.of(c);
  final scheme = skin.spec;
  final disabled = tap == null;
  return DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: disabled
            ? [Colors.black26, Colors.black26]
            : scheme.balanceGradient,
      ),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: disabled
            ? Colors.white12
            : (skin.suite > 0
                  ? scheme.highlight.withValues(alpha: 0.58)
                  : Colors.white.withValues(alpha: 0.28)),
        width: 1.1,
      ),
      boxShadow: disabled
          ? null
          : [
              BoxShadow(
                color: scheme.balanceGradient.last.withValues(alpha: 0.34),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: CustomPaint(
        painter: disabled ? null : _PlanButtonOrnamentPainter(scheme),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white70,
            minimumSize: const Size(double.infinity, 52),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          onPressed: tap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                    width: 0.8,
                  ),
                ),
                child: Center(
                  child: themedKind != null
                      ? ShopThemedIcon(
                          kind: themedKind,
                          fallback: icon,
                          size: 16,
                          color: Colors.white,
                          onSolidBackground: true,
                        )
                      : Icon(icon, size: 17, color: Colors.white),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              if (skin.suite > 0 && !disabled) ...[
                const SizedBox(width: 8),
                Charm(skin.suite, size: 14),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _page(
  String title,
  List<Widget> children, {
  Widget? trailing,
  Widget? bottom,
  Future<void> Function()? refresh,
}) {
  Widget scroll = ListView(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    physics: const AlwaysScrollableScrollPhysics(),
    children: children,
  );
  if (refresh != null) {
    scroll = RefreshIndicator(onRefresh: refresh, child: scroll);
  }
  return JadeGlassPageScaffold(
    title: title,
    trailing: trailing,
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(child: scroll),
          if (bottom != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: bottom,
            ),
        ],
      ),
    ),
  );
}

class _Trail extends CustomPainter {
  final Color color;
  _Trail(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 130;
    canvas.scale(s, s);
    final path = Path()
      ..moveTo(4, 100)
      ..cubicTo(25, 55, 93, 104, 105, 66)
      ..cubicTo(120, 25, 25, 68, 54, 18);
    final pen = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final part in path.computeMetrics()) {
      for (double i = 0; i < part.length; i += 8) {
        canvas.drawPath(part.extractPath(i, i + 3.5), pen);
      }
    }
    for (final o in [
      const Offset(5, 99),
      const Offset(106, 64),
      const Offset(54, 18),
    ]) {
      canvas.drawCircle(o, 12, Paint()..color = color.withValues(alpha: .17));
      canvas.drawCircle(o, 5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_Trail old) => color != old.color;
}

Widget _banner(
  BuildContext c,
  String eyebrow,
  String title,
  String subtitle, {
  double? progress,
  VoidCallback? onTap,
}) {
  final skin = ShopSkin.of(c);
  return GestureDetector(
    onTap: onTap,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image(
              image: skin.suite == 0
                  ? const AssetImage('assets/images/profile/jade_mist.webp')
                  : wallImageProvider(skin.suite),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => ColoredBox(color: skin.spec.deep),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    skin.spec.balanceGradient.first.withValues(alpha: .99),
                    skin.spec.balanceGradient.last.withValues(alpha: .48),
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: ColoredBox(color: Color(0x35001216))),
          Positioned(
            right: -8,
            top: 12,
            child: CustomPaint(
              size: const Size(124, 110),
              painter: _Trail(skin.spec.highlight),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: skin.spec.highlight.withValues(
                                alpha: 0.45,
                              ),
                              width: 0.9,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.route_rounded,
                                color: skin.spec.highlight,
                                size: 15,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  eyebrow,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (skin.suite > 0 || onTap != null)
                      const SizedBox(width: 8),
                    if (skin.suite > 0) ...[
                      Charm(skin.suite, size: 16),
                      if (onTap != null) const SizedBox(width: 6),
                    ],
                    if (onTap != null)
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.only(right: 66),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Colors.white,
                    height: 1.5,
                    fontSize: 14,
                  ),
                ),
                if (progress != null) ...[
                  _gap,
                  TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 500),
                    tween: Tween(end: progress),
                    builder: (_, v, _) => LinearProgressIndicator(
                      value: v,
                      color: skin.spec.highlight,
                      backgroundColor: Colors.white24,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});
  @override
  State<ToolsPage> createState() => _ToolsState();
}

class _ToolsState extends State<ToolsPage> {
  PlanData? recent;
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final result = await _call('list');
      final active = (result['plans'] as List).cast<PlanData>().where(
        (p) => p['pending'] != true && p['ended'] != true,
      );
      if (mounted) setState(() => recent = active.firstOrNull);
    } catch (_) {
      if (mounted) setState(() => recent = null);
    }
  }

  @override
  Widget build(BuildContext c) => _page('工具', [
    _banner(
      c,
      '效率工具',
      '计划导图',
      '安排每一站，和好友一起出发',
      onTap: () async {
        await _push(c, const _Plans());
        if (mounted) _refresh();
      },
    ),
    _gap,
    DriveBanner(onTap:()=>_push(c,const DrivePage())),
    if (recent != null) ...[
      _gap,
      _heading('最近计划'),
      JadeGlassCard(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          leading: _planIconBadge(c, Icons.flag_rounded, size: 42, iconSize: 20),
          title: Text(
            recent!['title'],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: _small(
            c,
            '完成 ${_progress(recent!)} / ${_nodes(recent!).length} 站 · 继续查看',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await openPlan(c, recent!['id']);
            if (mounted) _refresh();
          },
        ),
      ),
    ],
  ], refresh: _refresh);
}

class _Plans extends StatefulWidget {
  const _Plans();
  @override
  State<_Plans> createState() => _PlansState();
}

class _PlansState extends State<_Plans> {
  List<PlanData>? plans;
  String? error;
  int tab = 0;
  Timer? timer;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        load();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    final g = ++generation;
    try {
      final result = <PlanData>[];
      String? before;
      do {
        final r = await _call('list', {if (before != null) 'before': before});
        if (!mounted || g != generation) return;
        result.addAll((r['plans'] as List).cast<PlanData>());
        before = r['before'];
      } while (before != null);
      int end(PlanData p) => _nodes(p).lastOrNull?['due'] ?? 0;
      result.sort((a, b) {
        if (a['ended'] != b['ended']) return a['ended'] == true ? 1 : -1;
        return a['ended'] == true
            ? end(b).compareTo(end(a))
            : end(a).compareTo(end(b));
      });
      setState(() {
        plans = result;
        error = null;
      });
    } catch (e) {
      if (mounted && g == generation) setState(() => error = _error(e));
    }
  }

  Future<void> edit([PlanData? draft]) async {
    final id = await _push<String>(context, _Editor(draft: draft));
    if (!mounted) return;
    if (id != null) await openPlan(context, id);
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    final draft = _draft();
    final list = plans
        ?.where(
          (p) => p['pending'] == true ? tab == 2 : p['ended'] == (tab == 1),
        )
        .toList();
    return _page(
      '计划导图',
      [
        _tabs(
          c,
          ['进行中', '以往计划', '邀请'],
          tab,
          (i) => setState(() => tab = i),
          icons: const [
            Icons.explore_rounded,
            Icons.history_rounded,
            Icons.mark_email_unread_rounded,
          ],
        ),
        _gap,
        if (draft != null) ...[
          JadeGlassCard(
            child: ListTile(
              leading: _planIconBadge(
                c,
                Icons.edit_note_rounded,
                size: 38,
                iconSize: 20,
              ),
              title: Text(
                '草稿 · ${draft["title"]}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: _p(c).textSecondary,
              ),
              onTap: () => edit(PlanData.from(draft)),
            ),
          ),
          _gap,
        ],
        if (error != null)
          Align(
            alignment: Alignment.centerLeft,
            child: _actionPill(c, '$error · 重试', Icons.refresh_rounded, load),
          ),
        if (list == null && error == null)
          const Center(child: CircularProgressIndicator()),
        if (list != null && list.isEmpty)
          _banner(
            c,
            '计划导图',
            ['开始一段新旅程', '还没有以往计划', '暂无协作邀请'][tab],
            ['从第一个小目标开始', '最后一站到期后，计划会自动归档', '好友的计划邀请会出现在这里'][tab],
          ),
        if (list != null)
          for (final p in list) ...[
            _summary(
              c,
              p,
              () => openPlan(c, p['id']).then((_) {
                if (mounted) load();
              }),
            ),
            _gap,
          ],
      ],
      refresh: load,
      bottom: _button(c, '新建计划', Icons.add_rounded, () async {
        if (draft != null &&
            !await _confirm(c, '替换当前草稿？', '新建计划会覆盖本机尚未发布的草稿。', '新建')) {
          return;
        }
        if (mounted) edit();
      }),
    );
  }
}

Widget _summary(BuildContext c, PlanData plan, VoidCallback tap) {
  if (plan['pending'] == true) {
    return _banner(
      c,
      '${_name(plan["owner"])} 邀请你参加',
      plan['title'],
      plan['ended'] == true ? '计划已结束' : '共 ${plan["count"]} 个节点 · 查看邀请',
      onTap: tap,
    );
  }
  final nodes = _nodes(plan);
  final next = nodes.where((n) => n['status'] == 'todo').firstOrNull;
  final done = _progress(plan);
  final ended = plan['ended'] == true;
  return _banner(
    c,
    ended
        ? '已结束 · ${_date(nodes.last['due'], 'yyyy.MM.dd')}'
        : '进行中 · $done / ${nodes.length} 站',
    plan['title'],
    ended
        ? '完成 $done 站 · 完成率 ${(done * 100 / nodes.length).round()}%'
        : next == null
        ? '查看打卡记录'
        : '${_date(next["due"])}  ${next["title"]}',
    progress: done / nodes.length,
    onTap: tap,
  );
}

Widget _tabs(
  BuildContext c,
  List<String> labels,
  int selected,
  ValueChanged<int> change, {
  List<IconData>? icons,
}) {
  final skin = ShopSkin.of(c);
  final p = _p(c);
  final dark = Theme.of(c).brightness == Brightness.dark;
  final accent = skin.spec.accent(dark);
  final hi = skin.spec.highlight;
  return JadeGlassCard(
    radius: 20,
    padding: const EdgeInsets.all(4.5),
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => change(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 9.5,
                ),
                decoration: BoxDecoration(
                  gradient: i == selected
                      ? (skin.suite > 0
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  accent.withValues(alpha: dark ? 0.34 : 0.16),
                                  hi.withValues(alpha: dark ? 0.20 : 0.24),
                                ],
                              )
                            : LinearGradient(
                                colors: [
                                  p.tealTileBg,
                                  p.tealTileBg.withValues(alpha: 0.72),
                                ],
                              ))
                      : null,
                  borderRadius: BorderRadius.circular(15.5),
                  border: i == selected
                      ? Border.all(
                          color: (skin.suite > 0 ? hi : accent).withValues(
                            alpha: dark ? 0.48 : 0.38,
                          ),
                          width: 1.0,
                        )
                      : null,
                  boxShadow: i == selected
                      ? [
                          BoxShadow(
                            color: accent.withValues(alpha: dark ? 0.26 : 0.12),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (icons != null && i < icons.length) ...[
                          Icon(
                            icons[i],
                            size: 14.5,
                            color: i == selected ? accent : p.textSecondary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            labels[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: i == selected ? accent : p.textSecondary,
                              fontSize: 13.5,
                              fontWeight: i == selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3.5),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      width: i == selected ? 20 : 0,
                      height: 2.6,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient: LinearGradient(colors: [accent, hi]),
                        boxShadow: i == selected && skin.suite > 0
                            ? [
                                BoxShadow(
                                  color: hi.withValues(alpha: 0.75),
                                  blurRadius: 6,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

Future<InviteTarget?> pickDriveAudience(BuildContext context) =>
    _push<InviteTarget>(context, const _Contacts(groups: true));
