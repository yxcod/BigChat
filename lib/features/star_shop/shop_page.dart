import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme/app_effects_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_theme_controller.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/star_shell.dart';
import '../../utils/gloabl.dart';
import '../chat_effects/data/effect_pack_manager.dart';
import '../chat_effects/domain/chat_effect_sticker.dart';
import '../chat_effects/presentation/chat_effect_overlay.dart';
import '../drive/drive.dart'
    show
        buyMallDriveCapacity,
        hasDriveRequestOverride,
        loadMallDriveCapacity,
        sizeText;
import '../points/points_api.dart';
import 'purchase_history_page.dart';
import 'shop.dart';
import 'skin.dart';
import 'themed_icons.dart';

enum StarShopChannel { featured, suites, singles, effects, storage, props, games }

Future<void> openStarShop(
  BuildContext context, {
  bool settings = false,
  StarShopChannel initialChannel = StarShopChannel.featured,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        StarShopPage(settings: settings, initialChannel: initialChannel),
  ),
);

/// Compact Jade Glass entrance card displayed on "我的" page.
/// "我的装扮" has been relocated to "设置 → 外观与通知", keeping "我的" clean.
class ShopEntrances extends StatelessWidget {
  const ShopEntrances({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final radius = BorderRadius.circular(18);
    return Container(
      key: const ValueKey('star_shop_entrance_card'),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: radius,
        border: Border.all(color: palette.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openStarShop(context, settings: false),
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        spec.accent(palette.isDark).withValues(alpha: 0.22),
                        spec.highlight.withValues(alpha: 0.28),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: palette.softChipBorder,
                      width: 0.8,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: ShopThemedIcon(
                    kind: ShopThemedIconKind.shop,
                    fallback: Icons.storefront_rounded,
                    color: palette.accentIcon,
                    size: 22,
                  ),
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
                              '星贝商城',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.softChipBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: palette.softChipBorder,
                                width: 0.6,
                              ),
                            ),
                            child: Text(
                              '好物上新',
                              style: TextStyle(
                                color: palette.accentIcon,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '主题装扮 · 特效表情 · 趣味道具',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  color: palette.textSecondary,
                  size: 21,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

typedef _MallChannel = StarShopChannel;

class _UpcomingItem {
  const _UpcomingItem({
    required this.name,
    required this.desc,
    required this.status,
    required this.icon,
    required this.tint,
  });

  final String name;
  final String desc;
  final String status;
  final IconData icon;
  final Color tint;
}

const _upcomingCatalog = <_MallChannel, List<_UpcomingItem>>{
  _MallChannel.effects: [
    _UpcomingItem(
      name: '鎏金锦鲤 · 全屏特效',
      desc: '发送后双方屏幕跃起锦鲤流光祈福',
      status: '即将上新',
      icon: Icons.auto_awesome_rounded,
      tint: Color(0xFFEC4899),
    ),
    _UpcomingItem(
      name: '霜雪冬夜 · 全屏特效',
      desc: '柔白飞雪伴星辉缓缓飘落屏幕',
      status: '即将上新',
      icon: Icons.ac_unit_rounded,
      tint: Color(0xFF38BDF8),
    ),
    _UpcomingItem(
      name: '青莲涟漪 · 全屏特效',
      desc: '水墨青莲逐层盛开与清泉波纹',
      status: '设计中',
      icon: Icons.spa_rounded,
      tint: Color(0xFF10B981),
    ),
  ],
  _MallChannel.props: [
    _UpcomingItem(
      name: '星光传音喇叭',
      desc: '群聊高亮提醒与专属微光入场效果',
      status: '筹备中',
      icon: Icons.campaign_rounded,
      tint: Color(0xFFF59E0B),
    ),
    _UpcomingItem(
      name: '空间精选置顶卡',
      desc: '将喜爱的动态置顶展示在个人空间首位',
      status: '筹备中',
      icon: Icons.push_pin_rounded,
      tint: Color(0xFF0EA5E9),
    ),
    _UpcomingItem(
      name: '专属昵称徽标卡',
      desc: '在个人资料页点亮限时星贝纪念徽章',
      status: '筹备中',
      icon: Icons.workspace_premium_rounded,
      tint: Color(0xFF8B5CF6),
    ),
  ],
  _MallChannel.games: [
    _UpcomingItem(
      name: '全信对决 · 英雄战旗',
      desc: '对战开场展示专属星贝荣耀战旗',
      status: '筹备中',
      icon: Icons.flag_rounded,
      tint: Color(0xFF7C3AED),
    ),
    _UpcomingItem(
      name: '胜利结算星辉礼花',
      desc: '对局获胜时绽放定制欢呼粒子特效',
      status: '筹备中',
      icon: Icons.emoji_events_rounded,
      tint: Color(0xFFD97706),
    ),
  ],
};

class StarShopPage extends StatefulWidget {
  const StarShopPage({
    super.key,
    this.settings = false,
    this.initialChannel = StarShopChannel.featured,
    this.api = requestPoints,
    this.driveApi,
  });
  final bool settings;
  final StarShopChannel initialChannel;
  final PointRequest api;
  final Future<Map<String, dynamic>> Function(
    String op,
    Map<String, dynamic> data,
  )?
  driveApi;
  @override
  State<StarShopPage> createState() => _ShopState();
}

const _icons = [
  Icons.palette_outlined,
  Icons.landscape_outlined,
  Icons.chat_bubble_outline_rounded,
  Icons.account_circle_outlined,
  Icons.auto_awesome_outlined,
];

class _ShopState extends State<StarShopPage> {
  late final String owner = GlobalUtil().userName ?? '';
  late bool settings = widget.settings;
  ShopSnapshot? shop;
  late _MallChannel _channel = widget.initialChannel;
  final ChatEffectOverlayController _effectPreview =
      ChatEffectOverlayController();
  int _singleSlot = 2; // Default to chat bubbles for single items.
  bool busy = false;
  String? error;
  Map<String, dynamic>? _driveShop;
  bool _driveLoading = false;
  String? _driveError;
  List<int> draft = emptyLook;
  List<int>? saved;
  String get storageKey => 'qx.star.outfit.draft.v1.$owner';
  final keys = <String, String>{};
  bool get live => mounted && owner == (GlobalUtil().userName ?? '');
  int get suite => draft.every((s) => s == draft.first) ? draft.first : -1;

  List<Map<String, dynamic>> get _driveProducts {
    final raw = _driveShop?['products'];
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map && item['listed'] != false)
          Map<String, dynamic>.from(item),
    ];
  }

  bool get _hasListedDrivePacks => _driveProducts.isNotEmpty;

  String? _notice;
  Timer? _toast;

  @override
  void initState() {
    super.initState();
    unawaited(load());
    unawaited(loadSaved());
  }

  Future<void> loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (!live || raw == null || raw.isEmpty) return;
    List<int>? parsed;
    if (raw.contains(',')) {
      final parts = raw.split(',').map(int.tryParse).toList();
      if (parts.length == 5 &&
          parts.every((n) => n != null && n >= 0 && n <= maxDynamicSuiteId)) {
        parsed = parts.cast<int>();
      }
    } else if (RegExp(r'^[0-9]{5}$').hasMatch(raw)) {
      parsed = raw.split('').map(int.parse).toList();
    }
    if (parsed != null) setState(() => saved = parsed);
  }

  @override
  void dispose() {
    _toast?.cancel();
    _effectPreview.dispose();
    super.dispose();
  }

  void info(String text) {
    if (!live) return;
    _toast?.cancel();
    setState(() => _notice = text);
    _toast = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  Future<ShopSnapshot> send(PointData body) async {
    if (!live) throw const PointsError('账号已切换，请重新打开商城');
    final data = await widget.api({...body, 'account': owner});
    final state = ShopSnapshot(data);
    if (!live) throw const PointsError('账号已切换');
    Wardrobe.accept(owner, state);
    return state;
  }

  Future<void> _loadDriveCapacity() async {
    if (!live || owner.isEmpty) return;
    // Skip real HTTP requests during unit/widget tests that mock `api` without
    // configuring a drive hook.
    if (widget.driveApi == null &&
        !hasDriveRequestOverride &&
        widget.api != requestPoints) {
      return;
    }
    if (_driveLoading) return;
    setState(() {
      _driveLoading = true;
      _driveError = null;
    });
    try {
      final result = widget.driveApi != null
          ? await widget.driveApi!('mallCapacityShop', const {})
          : await loadMallDriveCapacity(owner);
      if (!live) return;
      if (result['code'] == 100) {
        setState(() {
          _driveShop = result;
          _driveError = null;
        });
      } else {
        setState(() {
          _driveShop = null;
          if (_channel == _MallChannel.storage) {
            _driveError = switch (result['code']) {
              423 => '请先前往私人云盘完成解锁，或升级服务端后再在商城购买',
              401 => '登录状态已过期，请重新登录',
              _ => '暂时无法加载云盘扩容商品，请稍后重试',
            };
          }
        });
      }
    } catch (_) {
      if (live) {
        setState(() {
          if (_channel == _MallChannel.storage) {
            _driveError = '暂时无法加载云盘扩容商品，请检查网络后重试';
          }
        });
      }
    } finally {
      if (mounted) setState(() => _driveLoading = false);
    }
  }

  Future<void> _buyDriveCapacity(Map<String, dynamic> product) async {
    final state = shop;
    final driveState = _driveShop;
    if (!live || busy || state == null || driveState == null) return;
    final sku = (product['sku'] as num?)?.toInt() ?? 0;
    final revision = (product['revision'] as num?)?.toInt() ?? 0;
    final gb = (product['gb'] as num?)?.toInt() ?? 0;
    final price = (product['price'] as num?)?.toInt() ?? 0;
    final name = (product['name'] ?? '云盘扩容包').toString();
    final extraGB = (driveState['extraGB'] as num?)?.toInt() ?? 0;
    final maxExtraGB = (driveState['maxExtraGB'] as num?)?.toInt() ?? 200;
    final quota = (driveState['quota'] as num?)?.toInt() ?? 5 * 1024 * 1024 * 1024;
    final balance = state.balance;
    if (sku <= 0 || gb <= 0 || price <= 0) return;
    if (extraGB + gb > maxExtraGB) {
      info('已达到云盘扩容上限（最多可累计扩容 $maxExtraGB GB）');
      return;
    }
    final afterQuota = quota + gb * 1024 * 1024 * 1024;
    final enough = balance >= price;
    final ok = await confirm(
      enough ? '确认购买云盘扩容' : '星贝不足',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$name · 永久增加 $gb GB',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text('容量变化：${sizeText(quota)} → ${sizeText(afterQuota)}'),
          const SizedBox(height: 4),
          const Text('购买后立即生效，容量随账号同步。可重复购买，每次确认都会扣款。'),
          const SizedBox(height: 14),
          Text(
            '本次支付 $price 枚星贝',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          Text(
            '当前可用 ${pointsText(balance)} 枚，${enough ? "购买后剩余" : "还差"} ${pointsText((balance - price).abs())} 枚',
          ),
        ],
      ),
      '确认支付 $price 枚',
      allowed: enough,
    );
    if (!ok || !live || busy || _driveShop != driveState) return;
    setState(() => busy = true);
    try {
      final result = widget.driveApi != null
          ? await widget.driveApi!('mallCapacityBuy', {
              'sku': sku,
              'revision': revision,
              'beforeGB': extraGB,
            })
          : await buyMallDriveCapacity(
              owner,
              sku: sku,
              revision: revision,
              beforeGB: extraGB,
            );
      if (!live) return;
      if (result['code'] == 100) {
        ShopSnapshot? refreshedShop;
        try {
          refreshedShop = await send({'op': 'shop'});
        } catch (_) {}
        if (!live) return;
        setState(() {
          _driveShop = result;
          _driveError = null;
          if (refreshedShop != null) shop = refreshedShop;
        });
        final nextQuota = (result['quota'] as num?)?.toInt() ?? afterQuota;
        info('扩容成功，当前云盘总容量 ${sizeText(nextQuota)}');
      } else {
        final msg = switch (result['code']) {
          409 => '商品价格或当前容量已变化，已为你刷新最新信息',
          422 => '可用星贝不足，请核对余额',
          423 => '请先前往私人云盘解锁，或更新服务端后重试',
          454 => '已达到云盘扩容上限',
          401 => '登录状态已变更，请重新登录',
          _ => '未能确认扩容订单，请刷新容量并核对星贝流水，避免重复购买',
        };
        info(msg);
        unawaited(_loadDriveCapacity());
        try {
          final next = await send({'op': 'shop'});
          if (live) setState(() => shop = next);
        } catch (_) {}
      }
    } catch (_) {
      if (!live) return;
      info('未能确认扩容订单，请刷新容量并核对星贝流水，避免重复购买');
      unawaited(_loadDriveCapacity());
      try {
        final next = await send({'op': 'shop'});
        if (live) setState(() => shop = next);
      } catch (_) {}
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final driveFuture = _loadDriveCapacity();
    try {
      final next = await send({'op': 'shop'});
      if (live) {
        setState(() {
          if (shop == null) draft = next.styles;
          shop = next;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is PointsError ? e.message : '暂时无法加载装扮，请检查网络后重试',
        );
      }
    } finally {
      await driveFuture;
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(
    String title,
    Widget body,
    String action, {
    bool allowed = true,
  }) async {
    return await showAppSheet<bool>(
          context: context,
          builder: (ctx) => AppSheet(
            title: Text(title),
            content: body,
            actions: [
              AppModalAction(
                onPressed: () => Navigator.pop(ctx, false),
                secondary: true,
                child: const Text('取消'),
              ),
              AppModalAction(
                onPressed: allowed ? () => Navigator.pop(ctx, true) : null,
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> commit(PointData request, {required bool purchase}) async {
    if (!live || busy) return;
    setState(() => busy = true);
    try {
      final next = await send(request);
      if (!live) return;
      if (purchase &&
          !next.owns(request['suite'] as int, (request['part'] as int) - 1)) {
        throw const PointsError('尚未确认购买，请核对购买记录');
      }
      setState(() {
        shop = next;
        if (!purchase) draft = next.styles;
      });
      info(purchase ? '已购买，装扮可永久使用。确认搭配后点「应用」' : '已应用装扮');
    } catch (e) {
      if (!live) return;
      try {
        final next = await send({'op': 'shop'});
        if (!live) return;
        setState(() => shop = next);
        if (purchase &&
            next.owns(request['suite'] as int, (request['part'] as int) - 1)) {
          info('已核实拥有该装扮，请在购买记录查看实际扣款');
          return;
        }
      } catch (_) {
        if (live) setState(() => error = '暂时无法核对结果，请刷新后查看购买记录与当前搭配');
      }
      info(e is PointsError ? e.message : '未收到确认，请核对购买记录及已拥有的装扮');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> buy(int s, int k) async {
    final state = shop!;
    if (!state.isAvailableOnServer(s)) {
      info('「${ShopCatalog.nameOf(s)}」暂未开放购买或需更新服务端，目前可全屏试穿预览');
      return;
    }
    final cost = state.due(s, k);
    if (busy || cost == 0) return;
    final enough = state.balance >= cost;
    final complete = cost == state.due(s, -1);
    final ok = await confirm(
      enough ? '确认购买' : '星贝不足',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${ShopCatalog.nameOf(s)} · ${k < 0 ? "完整套装" : ShopCatalog.pieceNameOf(s, k)} · 永久',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (complete && state.spentOf(s) > 0)
            Text('套装原价 ${state.bundlePriceOf(s)} 枚，已抵扣 ${state.spentOf(s)} 枚'),
          if (complete) const Text('本次将解锁该套装全部五项'),
          const SizedBox(height: 14),
          Text(
            '本次支付 $cost 枚星贝',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          Text(
            '当前可用 ${pointsText(state.balance)} 枚，${enough ? "购买后剩余" : "还差"} ${pointsText((state.balance - cost).abs())} 枚',
          ),
        ],
      ),
      '确认支付 $cost 枚',
      allowed: enough,
    );
    if (!ok || !live || busy || shop != state) return;
    final key = keys.putIfAbsent('$s/$k/$cost', requestKey);
    await commit(state.purchase(s, k, key), purchase: true);
  }

  void _previewEffect(ChatEffectSticker sticker) {
    HapticFeedback.mediumImpact();
    _effectPreview.clear();
    _effectPreview.play(sticker, force: true);
  }

  Future<void> _buyEffect({
    required String effectId,
    required String title,
    required int cost,
    required bool availableOnServer,
    String? detail,
    ChatEffectSticker? celebrateSticker,
  }) async {
    final state = shop;
    if (state == null || busy || cost <= 0) return;
    if (!availableOnServer) {
      info('服务端尚未启用特效表情购买接口，请先更新并重启服务端；目前可免费点击「试看」体验全屏特效');
      return;
    }
    final enough = state.balance >= cost;
    final ok = await confirm(
      enough ? '确认购买特效表情' : '星贝不足',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$title · 永久解锁',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (detail != null && detail.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(detail),
          ],
          const SizedBox(height: 4),
          const Text('发送后对方无论是否购买，均可在聊天中看到完整全屏特效。'),
          const SizedBox(height: 14),
          Text(
            '本次支付 $cost 枚星贝',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          Text(
            '当前可用 ${pointsText(state.balance)} 枚，${enough ? "购买后剩余" : "还差"} ${pointsText((state.balance - cost).abs())} 枚',
          ),
        ],
      ),
      '确认支付 $cost 枚',
      allowed: enough,
    );
    if (!ok || !live || busy || shop != state) return;
    final key = keys.putIfAbsent('fx/$effectId/$cost', requestKey);
    setState(() => busy = true);
    try {
      final next = await send(state.purchaseEffect(effectId, cost, key));
      if (!live) return;
      setState(() => shop = next);
      info('已永久解锁「$title」，前往聊天表情面板即可发送！');
      if (celebrateSticker != null) {
        _previewEffect(celebrateSticker);
      }
    } catch (e) {
      if (!live) return;
      try {
        final next = await send({'op': 'shop'});
        if (!live) return;
        setState(() => shop = next);
      } catch (_) {}
      info(e is PointsError ? e.message : '未收到购买确认，请刷新后核对购买记录');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> apply() async {
    final state = shop!;
    if (busy) return;
    if (!state.canWear(draft)) {
      final missing = [
        for (int k = 0; k < 5; k++)
          if (!state.owns(draft[k], k)) k,
      ];
      final chosen = await showAppSheet<int>(
        context: context,
        builder: (ctx) => AppSheet(
          title: const Text('搭配中还有未购单件'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('补齐约需 ${state.missingCost(draft)} 枚星贝，同套累计按套价封顶。点选单件后分别确认。'),
              for (final k in missing)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(ShopCatalog.pieceNameOf(draft[k], k)),
                  subtitle: Text(slots[k]),
                  trailing: Text('单买 ${state.due(draft[k], k)} 枚 ›'),
                  onTap: () => Navigator.pop(ctx, k),
                ),
            ],
          ),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(ctx, -1),
              child: const Text('未购项保留原样'),
            ),
          ],
        ),
      );
      if (chosen == null || !live) return;
      if (chosen >= 0) {
        await buy(draft[chosen], chosen);
        return;
      }
      setState(
        () => draft = [
          for (int k = 0; k < 5; k++)
            missing.contains(k) ? state.styles[k] : draft[k],
        ],
      );
      info('请确认调整后的搭配，再点应用');
      return;
    }
    await commit({
      'op': 'wearStyle',
      'styles': draft,
      'revision': state.revision,
    }, purchase: false);
  }

  Future<void> reset() async {
    if (await confirm(
          '恢复默认装扮？',
          const Text('将恢复原来的主题、聊天背景、气泡、头像和按键效果，已购装扮仍会保留。'),
          '恢复默认',
        ) &&
        live) {
      setState(() => draft = emptyLook);
      await apply();
    }
  }

  Future<void> save() async {
    final look = draft;
    final prefs = await SharedPreferences.getInstance();
    if (!live) return;
    final ok = await prefs.setString(storageKey, look.join(','));
    if (live && ok) setState(() => saved = look);
    info(ok ? '已保存本机最近一次试搭' : '未能保存试搭');
  }

  void history() {
    final current = shop;
    if (current == null) return;
    unawaited(
      openStarShopHistory(
        context,
        initialShop: current,
        api: widget.api,
        owner: owner,
        onUpdated: (next) {
          if (live) setState(() => shop = next);
        },
      ),
    );
  }

  void choose(int k) async {
    final state = shop!;
    final optionIds = [
      for (final item in state.wardrobeSuites) item.id,
      0,
    ];
    final s = await showAppSheet<int>(
      context: context,
      builder: (ctx) => AppSheet(
        title: Text(slots[k]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in optionIds)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: sample(s, k),
                title: Text(ShopCatalog.pieceNameOf(s, k)),
                subtitle: Text(
                  s == 0
                      ? '默认'
                      : state.owns(s, k)
                      ? '已拥有'
                      : '试用 · ${state.due(s, k)} 枚星贝',
                ),
                trailing: draft[k] == s
                    ? Icon(
                        Icons.check_circle_rounded,
                        color: JadeGlassPalette.of(context).accentIcon,
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, s),
              ),
          ],
        ),
      ),
    );
    if (s != null && live) setState(() => draft = List.of(draft)..[k] = s);
  }

  Widget sample(int s, int k, {double width = 54, double height = 50}) {
    final spec = ShopSkin.suiteSpec(s);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: width,
        height: height,
        child: k == 1 && s != 0
            ? Image(
                image: wallImageProvider(s),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
                alignment: const Alignment(0, -.65),
              )
            : DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      spec.lightBg,
                      spec.highlight.withValues(alpha: 0.32),
                    ],
                  ),
                ),
                child: Center(
                  child: k == 3
                      ? DressedAvatar(
                          style: s,
                          child: const CircleAvatar(
                            radius: 15,
                            backgroundImage: AssetImage(
                              'assets/images/star_shop/girl.webp',
                            ),
                          ),
                        )
                      : k == 2
                      ? FittedBox(
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: StyledBubble(
                              style: s,
                              child: const Text('你好'),
                            ),
                          ),
                        )
                      : k == 0
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: spec.accentLight,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            Transform.translate(
                              offset: const Offset(-5, 0),
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: spec.highlight,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : Icon(_icons[k], color: spec.accentLight, size: 22),
                ),
              ),
      ),
    );
  }

  Future<void> preview(List<int> look, {int? product, int k = -1}) async {
    final state = shop!;
    final cost = product == null ? 0 : state.due(product, k);
    final accept = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _TryOn(
          look: look,
          name: product == null
              ? '搭配预览'
              : k < 0
              ? ShopCatalog.nameOf(product)
              : ShopCatalog.pieceNameOf(product, k),
          cost: cost,
        ),
      ),
    );
    if (accept != true || !live || busy) return;
    setState(() {
      draft = look;
      settings = true;
    });
    if (product != null && cost > 0) await buy(product, k);
  }

  // ==================== Plan 1: 玉璃百货 · 顶部频道 + 楼层橱窗 ====================

  Widget _buildBalanceStrip(ShopSnapshot state, JadeGlassPalette palette) {
    return JadeGlassCard(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: palette.emeraldTileBg,
              borderRadius: BorderRadius.circular(11),
            ),
            alignment: Alignment.center,
            child: const StarShell(size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '可用星贝',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '${pointsText(state.balance)} 枚星贝',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: palette.softChipBg,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: history,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                child: Text(
                  '购买记录',
                  style: TextStyle(
                    color: palette.accentIcon,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChannelTabs(JadeGlassPalette palette) {
    final spec = ShopSkin.of(context).spec;
    final channels = [
      (_MallChannel.featured, '精选'),
      (_MallChannel.suites, '主题套装'),
      (_MallChannel.singles, '单件装扮'),
      (_MallChannel.effects, '特效表情'),
      if (_hasListedDrivePacks || _channel == _MallChannel.storage)
        (_MallChannel.storage, '云盘扩容'),
      (_MallChannel.props, '趣味道具'),
      (_MallChannel.games, '游戏特权'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          for (final (ch, label) in channels) ...[
            Builder(
              builder: (_) {
                final active = _channel == ch;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    key: ValueKey('mall_tab_${ch.name}'),
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _channel = ch);
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          gradient: active
                              ? LinearGradient(
                                  colors: spec.buttonGradient(palette.isDark),
                                )
                              : null,
                          color: active ? null : palette.glassCardBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: active
                                ? Colors.transparent
                                : palette.glassCardBorder,
                          ),
                          boxShadow: active
                              ? [
                                  BoxShadow(
                                    color: spec
                                        .accent(palette.isDark)
                                        .withValues(alpha: 0.28),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: active
                                ? (palette.isDark ? spec.deep : Colors.white)
                                : palette.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSuitePriceLabel(ShopSnapshot state, int s, Color accent) {
    final owned = state.owns(s, -1);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const StarShell(size: 16),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            owned
                ? '已拥有'
                : '${state.spentOf(s) > 0 ? "补差 " : ""}${state.due(s, -1)} 枚',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  /// Large immersive gallery showcase card for a theme suite.
  Widget _buildSuiteGalleryCard(
    ShopSnapshot state,
    int s,
    JadeGlassPalette palette, {
    bool isHero = false,
  }) {
    final spec = ShopSkin.suiteSpec(s);
    final owned = state.owns(s, -1);
    return JadeGlassCard(
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Art stage with live avatar frame + bubble preview overlay
          SizedBox(
            height: isHero ? 156 : 142,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image(
                  image: wallImageProvider(s),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.high,
                  alignment: const Alignment(0, -0.58),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.14),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.44),
                      ],
                      stops: const [0, 0.45, 1],
                    ),
                  ),
                ),
                Positioned(
                  top: 10,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: spec.accentLight.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.4),
                        width: 0.7,
                      ),
                    ),
                    child: Text(
                      '${spec.badgeLabel} · 永久五件套',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (owned)
                  Positioned(
                    top: 10,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.52),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        '已解锁',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 10,
                  child: Row(
                    children: [
                      DressedAvatar(
                        style: s,
                        child: const CircleAvatar(
                          radius: 16,
                          backgroundImage: AssetImage(
                            'assets/images/star_shop/girl.webp',
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: StyledBubble(
                            style: s,
                            mine: false,
                            child: Text(
                              s == 1
                                  ? '听见深海的鲸歌了吗'
                                  : s == 2
                                  ? '今晚一起去看星环吧'
                                  : s == 3
                                  ? '樱花落在云朵上啦'
                                  : s == 4
                                  ? '已接入深空跃迁频道'
                                  : '晨曦轨道信号清晰',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Frosted footer info bar
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ShopCatalog.nameOf(s),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        spec.tagline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _buildSuitePriceLabel(state, s, palette.accentIcon),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [spec.accentLight, spec.accentEndLight],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: spec.accentLight.withValues(alpha: 0.30),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      onTap: () => preview(List.filled(5, s), product: s),
                      borderRadius: BorderRadius.circular(20),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 9,
                        ),
                        child: Text(
                          '试用套装',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickCategoryGrid(JadeGlassPalette palette) {
    final entries = [
      (
        _MallChannel.suites,
        Icons.palette_rounded,
        '主题套装',
        palette.emeraldTileBg,
        palette.accentIcon,
        '热卖',
      ),
      (
        _MallChannel.singles,
        Icons.auto_fix_high_rounded,
        '单件好物',
        palette.tealTileBg,
        palette.tealIcon,
        '',
      ),
      (
        _MallChannel.effects,
        Icons.celebration_rounded,
        '特效表情',
        const Color(0x22EC4899),
        const Color(0xFFDB2777),
        '上新',
      ),
      if (_hasListedDrivePacks)
        (
          _MallChannel.storage,
          Icons.cloud_upload_rounded,
          '云盘扩容',
          const Color(0x220EA5E9),
          const Color(0xFF0284C7),
          '在售',
        )
      else
        (
          _MallChannel.props,
          Icons.card_giftcard_rounded,
          '趣味道具',
          const Color(0x22F59E0B),
          const Color(0xFFD97706),
          '',
        ),
    ];
    return JadeGlassCard(
      radius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        children: [
          for (final (ch, icon, label, bg, fg, badge) in entries)
            Expanded(
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _channel = ch);
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              alignment: Alignment.center,
                              child: Icon(icon, color: fg, size: 21),
                            ),
                            if (badge.isNotEmpty)
                              Positioned(
                                top: -4,
                                right: -7,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.accentIcon,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    badge,
                                    style: TextStyle(
                                      color: palette.isDark
                                          ? ShopSkin.of(context).spec.deep
                                          : Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFeaturedChannel(ShopSnapshot state, JadeGlassPalette palette) {
    final sale = state.storeSuites;
    final heroId = sale.isNotEmpty ? sale.first.id : 1;
    final rest = sale.where((e) => e.id != heroId).toList(growable: false);
    final orderedRest = [
      ...rest.where((e) => e.id >= 4).toList().reversed,
      ...rest.where((e) => e.id < 4),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 焦点主推卡片
        _buildSuiteGalleryCard(state, heroId, palette, isHero: true),
        const SizedBox(height: 12),
        // 四宫格综合品类金刚区
        _buildQuickCategoryGrid(palette),
        if (_hasListedDrivePacks) ...[
          const SizedBox(height: 16),
          _buildFeaturedStorageSection(state, palette),
        ],
        const SizedBox(height: 16),
        // 楼层一：人气主题套装（自动展示所有在售新老套装）
        _SectionHeader(
          title: '人气个性装扮',
          actionLabel: '查看全部',
          palette: palette,
          onAction: () => setState(() => _channel = _MallChannel.suites),
        ),
        const SizedBox(height: 8),
        for (int i = 0; i < orderedRest.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildCompactSuiteCard(state, orderedRest[i].id, palette),
              ),
              const SizedBox(width: 10),
              if (i + 1 < orderedRest.length)
                Expanded(
                  child: _buildCompactSuiteCard(
                    state,
                    orderedRest[i + 1].id,
                    palette,
                  ),
                )
              else
                const Spacer(),
            ],
          ),
        ],
        const SizedBox(height: 16),
        // 楼层二：热卖单件好物（横向滑动，自动涵盖全部在售套装）
        _SectionHeader(
          title: '热卖装扮单件',
          actionLabel: '更多单件',
          palette: palette,
          onAction: () => setState(() => _channel = _MallChannel.singles),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (int i = 0; i < sale.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                _buildHorizontalSingleCard(state, sale[i].id, 2, palette),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        // 楼层三：新品类持续上新预告卡
        JadeGlassCard(
          radius: 18,
          child: InkWell(
            onTap: () => setState(() => _channel = _MallChannel.effects),
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  JadeGlassIconBox(
                    icon: Icons.auto_awesome_rounded,
                    background: palette.softChipBg,
                    color: palette.accentIcon,
                    size: 38,
                    iconSize: 20,
                    radius: 12,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '9 款全新全屏特效表情已上新（含金龙腾云 / 碎屏雷霆 / 恶搞整蛊）',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '支持免费全屏试看、单枚解锁或优惠礼盒打包购',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: palette.textSecondary,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactSuiteCard(
    ShopSnapshot state,
    int s,
    JadeGlassPalette palette,
  ) {
    final spec = ShopSkin.suiteSpec(s);
    final owned = state.owns(s, -1);
    return JadeGlassCard(
      radius: 18,
      child: InkWell(
        onTap: () => preview(List.filled(5, s), product: s),
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 98,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image(
                    image: wallImageProvider(s),
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                    alignment: const Alignment(0, -0.6),
                  ),
                  Positioned(
                    top: 7,
                    left: 7,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: spec.accentLight.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        spec.badgeLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ShopCatalog.nameOf(s),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '永久全局五件套',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Expanded(
                        child: _buildSuitePriceLabel(
                          state,
                          s,
                          palette.accentIcon,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: palette.softChipBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          owned ? '搭配' : '试用',
                          style: TextStyle(
                            color: palette.accentIcon,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHorizontalSingleCard(
    ShopSnapshot state,
    int s,
    int k,
    JadeGlassPalette palette,
  ) {
    final owned = state.owns(s, k);
    return SizedBox(
      width: 156,
      child: JadeGlassCard(
        radius: 18,
        child: InkWell(
          onTap: () => preview(List.of(draft)..[k] = s, product: s, k: k),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sample(s, k, width: 136, height: 68),
                const SizedBox(height: 8),
                Text(
                  ShopCatalog.pieceNameOf(s, k),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${ShopCatalog.nameOf(s)} · ${slots[k]}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.textSecondary, fontSize: 11),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const StarShell(size: 13),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              owned ? '已拥有' : '${state.due(s, k)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.accentIcon,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '试用 ›',
                      maxLines: 1,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuitesChannel(ShopSnapshot state, JadeGlassPalette palette) {
    final sale = state.storeSuites;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in sale) ...[
          _buildSuiteGalleryCard(state, item.id, palette),
          const SizedBox(height: 12),
        ],
        JadeGlassCard(
          radius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Text(
            '套装含应用配色、聊天背景、气泡、头像框与按键特效。已购单件抵扣同套价格，付满套装价自动解锁余下单件。',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12.5,
              height: 1.55,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSinglesChannel(ShopSnapshot state, JadeGlassPalette palette) {
    final k = _singleSlot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (int j = 0; j < 5; j++)
              ChoiceChip(
                label: Text(slots[j]),
                selected: k == j,
                showCheckmark: false,
                selectedColor: palette.accentIcon,
                backgroundColor: palette.glassCardBg,
                side: BorderSide(
                  color: k == j ? palette.accentIcon : palette.glassCardBorder,
                ),
                labelStyle: TextStyle(
                  color: k == j
                      ? (palette.isDark
                            ? ShopSkin.of(context).spec.deep
                            : Colors.white)
                      : palette.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => setState(() => _singleSlot = j),
              ),
          ],
        ),
        const SizedBox(height: 12),
        // 2-column showcase grid on normal screens, responsive single-row safe
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCol =
                constraints.maxWidth >= 320 &&
                MediaQuery.textScalerOf(context).scale(14) <= 18;
            final sale = state.storeSuites;
            if (!twoCol) {
              return Column(
                children: [
                  for (final item in sale) ...[
                    _buildSingleGridCard(state, item.id, k, palette),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            }
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final item in sale)
                  SizedBox(
                    width: (constraints.maxWidth - 10) / 2,
                    child: _buildSingleGridCard(state, item.id, k, palette),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        JadeGlassCard(
          radius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Text(
            '单件可与任意套装自由混搭；购买同套装多件单品时自动按套装价格封顶抵扣。',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12.5,
              height: 1.55,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSingleGridCard(
    ShopSnapshot state,
    int s,
    int k,
    JadeGlassPalette palette,
  ) {
    final owned = state.owns(s, k);
    return JadeGlassCard(
      radius: 20,
      child: InkWell(
        onTap: () => preview(List.of(draft)..[k] = s, product: s, k: k),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (_, box) => sample(s, k, width: box.maxWidth, height: 86),
              ),
              const SizedBox(height: 9),
              Text(
                ShopCatalog.pieceNameOf(s, k),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${ShopCatalog.nameOf(s)} · 永久',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.textSecondary, fontSize: 11.5),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const StarShell(size: 14),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            owned ? '已拥有' : '${state.due(s, k)} 枚',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.accentIcon,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.softChipBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      owned ? '使用' : '试用',
                      style: TextStyle(
                        color: palette.accentIcon,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEffectsChannel(ShopSnapshot state, JadeGlassPalette palette) {
    return ValueListenableBuilder<int>(
      valueListenable: EffectPackManager.instance.revision,
      builder: (context, _, _) => _buildEffectsChannelBody(state, palette),
    );
  }

  Widget _buildEffectsChannelBody(ShopSnapshot state, JadeGlassPalette palette) {
    final spec = ShopSkin.of(context).spec;
    final epicItems = state.effectProducts
        .where((e) => e.category != 'funny' && (e.onSale || e.owned))
        .toList(growable: false);
    final funnyItems = state.effectProducts
        .where((e) => e.category == 'funny' && (e.onSale || e.owned))
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶部说明横幅
        JadeGlassCard(
          radius: 18,
          padding: const EdgeInsets.all(13),
          child: Row(
            children: [
              JadeGlassIconBox(
                icon: Icons.auto_awesome_rounded,
                background: palette.softChipBg,
                color: palette.accentIcon,
                size: 40,
                iconSize: 21,
                radius: 13,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '全屏聊天特效表情 · 永久解锁',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '原 3 款（烟花/爱心/流星）继续免费；以下 9 款可免费点击「试看」体验全屏特效，发送后对方无需购买即可观看！',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // 超值合集礼盒区
        if (state.effectBundles.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (var i = 0; i < state.effectBundles.length; i++) ...[
            if (i > 0) const SizedBox(height: 9),
            _buildEffectBundleBanner(state.effectBundles[i], palette, spec),
          ],
        ],
        // 分区一：史诗 · 浪漫精选
        if (epicItems.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              '✨ 史诗 · 浪漫精选（${epicItems.length} 款）',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 9),
          for (var i = 0; i < epicItems.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _buildEffectProductCard(epicItems[i], palette),
          ],
        ],
        // 分区二：恶搞 · 整蛊欢乐
        if (funnyItems.isNotEmpty) ...[
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              '🤪 恶搞 · 整蛊欢乐（${funnyItems.length} 款）',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 9),
          for (var i = 0; i < funnyItems.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _buildEffectProductCard(funnyItems[i], palette),
          ],
        ],
      ],
    );
  }

  Widget _buildEffectBundleBanner(
    StarEffectBundle bundle,
    JadeGlassPalette palette,
    ShopSuiteSpec spec,
  ) {
    final isFunny = bundle.group == 'funny';
    final grad = isFunny
        ? const [Color(0xFFF97316), Color(0xFFEC4899)]
        : const [Color(0xFFF59E0B), Color(0xFF10B981)];
    final save = (bundle.regularPrice - bundle.price).clamp(0, 999999);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            grad.first.withValues(alpha: palette.isDark ? 0.30 : 0.16),
            grad.last.withValues(alpha: palette.isDark ? 0.24 : 0.12),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: grad.first.withValues(alpha: palette.isDark ? 0.45 : 0.34),
          width: 1,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: grad),
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: Text(
              isFunny ? '🤪' : '🐉',
              style: const TextStyle(fontSize: 23),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        bundle.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (save > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: grad.first,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '立省 $save',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  bundle.allOwned
                      ? '已集齐本礼盒全部 ${bundle.totalCount} 款特效表情'
                      : '已解锁 ${bundle.ownedCount}/${bundle.totalCount} 款 · 礼盒价 ${bundle.price} 枚（原价 ${bundle.regularPrice} 枚，已购单枚自动抵扣）',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: bundle.allOwned || bundle.due <= 0 || busy
                ? null
                : () => _buyEffect(
                    effectId: bundle.id,
                    title: bundle.title,
                    cost: bundle.due,
                    availableOnServer: bundle.availableOnServer,
                    detail: bundle.spent > 0
                        ? '礼盒原价 ${bundle.price} 枚，已购单枚自动抵扣 ${bundle.spent} 枚，本次补齐剩余全部特效。'
                        : '一次打包永久解锁本分区全部 ${bundle.totalCount} 款全屏特效表情。',
                    celebrateSticker: isFunny
                        ? ChatEffectSticker.hammer
                        : ChatEffectSticker.dragon,
                  ),
            style: FilledButton.styleFrom(
              backgroundColor: grad.first,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              bundle.allOwned
                  ? '已集齐'
                  : '${bundle.spent > 0 ? "补差 " : ""}${bundle.due} 贝',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEffectProductCard(
    StarEffectProduct item,
    JadeGlassPalette palette,
  ) {
    final sticker = ChatEffectSticker.byId(item.id);
    final c1 = sticker?.primaryColor ?? const Color(0xFFF59E0B);
    final c2 = sticker?.secondaryColor ?? const Color(0xFF10B981);
    final emoji = sticker?.emoji ?? '✨';
    final scene = sticker?.scene ?? '';

    return JadeGlassCard(
      key: ValueKey('mall_effect_card_${item.id}'),
      radius: 20,
      padding: const EdgeInsets.all(13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 炫彩特效图标缩略图（点击直接免费全屏试看！）
          GestureDetector(
            onTap: sticker == null ? null : () => _previewEffect(sticker),
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [c1, c2],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: c1.withValues(alpha: 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Builder(
                builder: (_) {
                  final packThumb = EffectPackManager.instance.thumbFile(item.id);
                  if (packThumb != null) {
                    return Padding(
                      padding: const EdgeInsets.all(4),
                      child: Image.file(
                        packThumb,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            Text(emoji, style: const TextStyle(fontSize: 28)),
                      ),
                    );
                  }
                  if (sticker?.assetPath != null) {
                    return Padding(
                      padding: const EdgeInsets.all(4),
                      child: Image.asset(
                        sticker!.assetPath!,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            Text(emoji, style: const TextStyle(fontSize: 28)),
                      ),
                    );
                  }
                  return Text(emoji, style: const TextStyle(fontSize: 28));
                },
              ),
            ),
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
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (item.badge.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6.5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: c1.withValues(
                            alpha: palette.isDark ? 0.28 : 0.14,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          item.badge,
                          style: TextStyle(
                            color: c1,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  item.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                  ),
                ),
                if (scene.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    '场景：$scene',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textSecondary.withValues(alpha: 0.78),
                      fontSize: 10.5,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    OutlinedButton.icon(
                      key: ValueKey('mall_effect_preview_${item.id}'),
                      onPressed: sticker == null
                          ? null
                          : () => _previewEffect(sticker),
                      icon: const Icon(Icons.play_arrow_rounded, size: 15),
                      label: const Text('试看'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c1,
                        side: BorderSide(color: c1.withValues(alpha: 0.55)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (item.owned)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: palette.softChipBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 13.5,
                              color: palette.accentIcon,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '已拥有',
                              style: TextStyle(
                                color: palette.accentIcon,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      FilledButton(
                        key: ValueKey('mall_effect_buy_${item.id}'),
                        onPressed: busy || !item.onSale
                            ? null
                            : () => _buyEffect(
                                effectId: item.id,
                                title: item.title,
                                cost: item.price,
                                availableOnServer: item.availableOnServer,
                                detail: item.subtitle,
                                celebrateSticker: sticker,
                              ),
                        style: FilledButton.styleFrom(
                          backgroundColor: c1,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const StarShell(size: 13),
                            const SizedBox(width: 4),
                            Text(
                              item.onSale ? '${item.price} 购买' : '已下架',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeaturedStorageSection(
    ShopSnapshot state,
    JadeGlassPalette palette,
  ) {
    final products = _driveProducts;
    final driveState = _driveShop;
    if (products.isEmpty || driveState == null) return const SizedBox.shrink();
    final spec = ShopSkin.of(context).spec;
    final accent = spec.accent(palette.isDark);
    final quota = (driveState['quota'] as num?)?.toInt() ?? 5 * 1024 * 1024 * 1024;
    final extraGB = (driveState['extraGB'] as num?)?.toInt() ?? 0;
    final maxExtraGB = (driveState['maxExtraGB'] as num?)?.toInt() ?? 200;
    final remainingGB = (maxExtraGB - extraGB).clamp(0, maxExtraGB);
    final visible = products.take(2).toList(growable: false);
    const skyStart = Color(0xFF0EA5E9);
    const skyEnd = Color(0xFF2563EB);

    return Column(
      key: const ValueKey('mall_featured_drive_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: '云盘空间扩容',
          actionLabel: '查看全部',
          palette: palette,
          onAction: () => setState(() => _channel = _MallChannel.storage),
        ),
        const SizedBox(height: 8),
        JadeGlassCard(
          radius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Sculpted luminous header strip
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 11),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      skyStart.withValues(alpha: palette.isDark ? 0.24 : 0.14),
                      accent.withValues(alpha: palette.isDark ? 0.14 : 0.08),
                    ],
                  ),
                  border: Border(
                    bottom: BorderSide(color: palette.softChipBorder, width: 0.7),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [skyStart, skyEnd],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.42),
                          width: 0.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: skyEnd.withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.cloud_done_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '私人云盘 · 永久扩容',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            '当前总容量 ${sizeText(quota)} · 还可扩 $remainingGB GB',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: skyStart.withValues(
                          alpha: palette.isDark ? 0.28 : 0.14,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        '即买即用',
                        style: TextStyle(
                          color: Color(0xFF0284C7),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  children: [
                    for (int i = 0; i < visible.length; i++) ...[
                      if (i > 0) const SizedBox(height: 9),
                      _buildDrivePackRow(
                        visible[i],
                        state,
                        driveState,
                        palette,
                        compact: true,
                      ),
                    ],
                    if (products.length > visible.length) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () =>
                              setState(() => _channel = _MallChannel.storage),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text('还有 ${products.length - visible.length} 款扩容规格 ›'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStorageChannel(ShopSnapshot state, JadeGlassPalette palette) {
    final spec = ShopSkin.of(context).spec;
    final accent = spec.accent(palette.isDark);
    final driveState = _driveShop;
    final products = _driveProducts;
    const skyStart = Color(0xFF0EA5E9);
    const skyEnd = Color(0xFF2563EB);

    if (_driveLoading && driveState == null) {
      return JadeGlassCard(
        radius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 34),
        child: Column(
          children: [
            CircularProgressIndicator(color: accent),
            const SizedBox(height: 12),
            Text(
              '正在加载云盘扩容货架…',
              style: TextStyle(color: palette.textSecondary, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (driveState == null) {
      return JadeGlassCard(
        radius: 20,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            JadeGlassIconBox(
              icon: Icons.cloud_off_rounded,
              background: palette.softChipBg,
              color: palette.accentIcon,
              size: 48,
              iconSize: 24,
              radius: 15,
            ),
            const SizedBox(height: 12),
            Text(
              _driveError ?? '暂未获取到云盘扩容商品',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.tonal(
              onPressed: _driveLoading ? null : _loadDriveCapacity,
              child: const Text('重新加载'),
            ),
          ],
        ),
      );
    }

    final quota = (driveState['quota'] as num?)?.toInt() ?? 5 * 1024 * 1024 * 1024;
    final extraGB = (driveState['extraGB'] as num?)?.toInt() ?? 0;
    final maxExtraGB = (driveState['maxExtraGB'] as num?)?.toInt() ?? 200;
    final remainingGB = (maxExtraGB - extraGB).clamp(0, maxExtraGB);
    final progress = maxExtraGB > 0 ? (extraGB / maxExtraGB).clamp(0.0, 1.0) : 0.0;

    return Column(
      key: const ValueKey('mall_storage_channel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero Capacity Summary Card
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  skyStart.withValues(alpha: palette.isDark ? 0.28 : 0.16),
                  palette.glassCardBg,
                ),
                Color.alphaBlend(
                  accent.withValues(alpha: palette.isDark ? 0.22 : 0.12),
                  palette.glassCardBg,
                ),
              ],
            ),
            border: Border.all(
              color: skyStart.withValues(alpha: palette.isDark ? 0.42 : 0.36),
              width: 1.05,
            ),
            boxShadow: [
              BoxShadow(
                color: skyEnd.withValues(alpha: palette.isDark ? 0.24 : 0.12),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -18,
                top: -18,
                child: Container(
                  width: 118,
                  height: 118,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        skyStart.withValues(alpha: palette.isDark ? 0.26 : 0.20),
                        skyStart.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [skyStart, skyEnd],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.45),
                              width: 0.9,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: skyEnd.withValues(alpha: 0.30),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.cloud_done_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '私人云盘当前总容量',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                sizeText(quota),
                                key: const ValueKey('mall_drive_total_quota'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: palette.isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : Colors.white.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: skyStart.withValues(alpha: 0.32),
                            ),
                          ),
                          child: const Text(
                            '永久生效',
                            style: TextStyle(
                              color: Color(0xFF0284C7),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        color: skyStart,
                        backgroundColor: skyStart.withValues(alpha: 0.16),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          '基础 5 GB · 已扩容 $extraGB GB',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          '还可扩容 $remainingGB GB（上限 $maxExtraGB GB）',
                          style: TextStyle(
                            color: palette.accentIcon,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            '在售永久扩容包',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            '星贝直接兑换，购买后立即到账并随账号多端同步，支持多次叠加购买。',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (products.isEmpty)
          JadeGlassCard(
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
            child: Column(
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  size: 32,
                  color: palette.textSecondary,
                ),
                const SizedBox(height: 8),
                Text(
                  '暂无在售云盘扩容包',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '管理后台上架云盘扩容商品后，将自动展示在此处。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          )
        else
          for (int i = 0; i < products.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            JadeGlassCard(
              key: ValueKey('mall_drive_pack_${products[i]['sku']}'),
              radius: 19,
              padding: const EdgeInsets.all(13),
              child: _buildDrivePackRow(
                products[i],
                state,
                driveState,
                palette,
                compact: false,
              ),
            ),
          ],
      ],
    );
  }

  Widget _buildDrivePackRow(
    Map<String, dynamic> item,
    ShopSnapshot state,
    Map<String, dynamic> driveState,
    JadeGlassPalette palette, {
    required bool compact,
  }) {
    final sku = (item['sku'] as num?)?.toInt() ?? 0;
    final gb = (item['gb'] as num?)?.toInt() ?? 0;
    final price = (item['price'] as num?)?.toInt() ?? 0;
    final name = (item['name'] ?? '云盘扩容包').toString();
    final extraGB = (driveState['extraGB'] as num?)?.toInt() ?? 0;
    final maxExtraGB = (driveState['maxExtraGB'] as num?)?.toInt() ?? 200;
    final exceeds = extraGB + gb > maxExtraGB;
    final insufficient = state.balance < price;
    final spec = ShopSkin.of(context).spec;
    final canTap = !busy && !exceeds;
    final tierColors = gb >= 50
        ? const [Color(0xFF7C3AED), Color(0xFF2563EB)]
        : gb >= 20
        ? const [Color(0xFF0284C7), Color(0xFF0D9488)]
        : const [Color(0xFF0EA5E9), Color(0xFF38BDF8)];

    final inner = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: compact ? 58 : 66,
              height: compact ? 54 : 60,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: tierColors,
                ),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.44),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: tierColors.first.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        '+$gb',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          height: 1.05,
                        ),
                      ),
                    ),
                  ),
                  Text(
                    'GB',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.90),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: compact ? 14 : 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '永久增加 $gb GB · 支持叠加扩容',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const StarShell(size: 16),
                const SizedBox(width: 5),
                Text(
                  '$price 枚星贝',
                  style: TextStyle(
                    color: palette.accentIcon,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: canTap && !insufficient
                    ? LinearGradient(colors: spec.buttonGradient(palette.isDark))
                    : null,
                color: canTap && !insufficient ? null : palette.softChipBg,
                borderRadius: BorderRadius.circular(14),
                boxShadow: canTap && !insufficient
                    ? [
                        BoxShadow(
                          color: spec
                              .accent(palette.isDark)
                              .withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: FilledButton(
                key: ValueKey(
                  compact
                      ? 'mall_featured_drive_buy_$sku'
                      : 'mall_drive_buy_$sku',
                ),
                onPressed: canTap ? () => _buyDriveCapacity(item) : null,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  disabledBackgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: canTap && !insufficient
                      ? (palette.isDark ? spec.deep : Colors.white)
                      : palette.textSecondary,
                  disabledForegroundColor: palette.textSecondary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  exceeds
                      ? '超过上限'
                      : insufficient
                      ? '星贝不足'
                      : '立即扩容',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );

    if (!compact) return inner;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: palette.isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: palette.softChipBorder),
      ),
      child: inner,
    );
  }

  Widget _buildUpcomingChannel(_MallChannel channel, JadeGlassPalette palette) {
    final items = _upcomingCatalog[channel] ?? const [];
    final title = switch (channel) {
      _MallChannel.effects => '特效表情 · 即将上新',
      _MallChannel.props => '趣味道具 · 筹备中',
      _MallChannel.games => '游戏特权 · 筹备中',
      _ => '更多好物',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JadeGlassCard(
          radius: 20,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '星贝综合商城已为该品类预留标准货架，新商品上架后即可直接使用星贝兑换解锁。',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              for (int i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: palette.isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.white.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.softChipBorder),
                  ),
                  child: Row(
                    children: [
                      JadeGlassIconBox(
                        icon: items[i].icon,
                        background: items[i].tint.withValues(alpha: 0.16),
                        color: items[i].tint,
                        size: 42,
                        iconSize: 21,
                        radius: 13,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              items[i].desc,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: palette.softChipBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          items[i].status,
                          style: TextStyle(
                            color: palette.accentIcon,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: () => setState(() => _channel = _MallChannel.suites),
            child: const Text('先逛逛在售主题套装 ›'),
          ),
        ),
      ],
    );
  }

  Widget storeBody(ShopSnapshot state, JadeGlassPalette palette) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: _buildBalanceStrip(state, palette),
        ),
        _buildChannelTabs(palette),
        const SizedBox(height: 10),
        Expanded(
          child: RefreshIndicator(
            color: palette.accentIcon,
            onRefresh: load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                14,
                2,
                14,
                MediaQuery.paddingOf(context).bottom + 28,
              ),
              children: [
                switch (_channel) {
                  _MallChannel.featured =>
                    _buildFeaturedChannel(state, palette),
                  _MallChannel.suites => _buildSuitesChannel(state, palette),
                  _MallChannel.singles => _buildSinglesChannel(state, palette),
                  _MallChannel.effects => _buildEffectsChannel(state, palette),
                  _MallChannel.storage => _buildStorageChannel(state, palette),
                  _MallChannel.props ||
                  _MallChannel.games =>
                    _buildUpcomingChannel(_channel, palette),
                },
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ==================== 装扮设置（我的装扮）玉璃风重塑 ====================

  Widget outfit(ShopSnapshot state, JadeGlassPalette palette) {
    final current = suite < 0 ? '自定义搭配' : ShopCatalog.nameOf(suite);
    final previewWall = draft[1];
    final previewSpec = ShopSkin.suiteSpec(draft[0]);
    final isApplied =
        List.generate(5, (i) => draft[i] == state.styles[i]).every((e) => e);
    final activeSpec = ShopSkin.of(context).spec;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 18),
            children: [
              // 顶部实时试搭动态舞台卡
              JadeGlassCard(
                radius: 22,
                child: SizedBox(
                  height: 162,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (previewWall != 0)
                        Image(
                          image: wallImageProvider(previewWall),
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high,
                          alignment: const Alignment(0, -0.62),
                        )
                      else
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: palette.isDark
                                  ? previewSpec.mistDark
                                  : previewSpec.mistLight,
                            ),
                          ),
                        ),
                      if (previewWall != 0)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.28),
                                Colors.black.withValues(alpha: 0.14),
                                Colors.black.withValues(alpha: 0.45),
                              ],
                            ),
                          ),
                        ),
                      if (previewWall != 0)
                        ShopSuiteAmbientLayer(
                          suite: previewWall,
                          intensity: 0.85,
                        ),
                      Padding(
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '当前试搭',
                                        style: TextStyle(
                                          color: previewWall != 0
                                              ? Colors.white70
                                              : palette.textSecondary,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      Text(
                                        current,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: previewWall != 0
                                              ? Colors.white
                                              : palette.textPrimary,
                                          fontSize: 19,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: previewWall != 0
                                        ? Colors.white.withValues(alpha: 0.22)
                                        : palette.softChipBg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: previewWall != 0
                                          ? Colors.white.withValues(alpha: 0.35)
                                          : palette.softChipBorder,
                                    ),
                                  ),
                                  child: Text(
                                    isApplied ? '使用中' : '试搭中',
                                    style: TextStyle(
                                      color: previewWall != 0
                                          ? Colors.white
                                          : palette.accentIcon,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                DressedAvatar(
                                  style: draft[3],
                                  child: const CircleAvatar(
                                    radius: 19,
                                    backgroundImage: AssetImage(
                                      'assets/images/star_shop/girl.webp',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: StyledBubble(
                                      style: draft[2],
                                      mine: false,
                                      child: const Text('今天也要开心呀'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // 快捷操作胶囊行
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _OutfitChipAction(
                    label: '当前使用',
                    palette: palette,
                    onTap: () => setState(() => draft = state.styles),
                  ),
                  if (draft.first > 0 && suite < 0)
                    _OutfitChipAction(
                      label: '跟随整套主题',
                      palette: palette,
                      onTap: () =>
                          setState(() => draft = List.filled(5, draft.first)),
                    ),
                  if (saved != null)
                    _OutfitChipAction(
                      label: '载入试搭',
                      palette: palette,
                      onTap: () => setState(() => draft = saved!),
                    ),
                  _OutfitChipAction(
                    label: '保存试搭',
                    palette: palette,
                    onTap: save,
                  ),
                  _OutfitChipAction(
                    label: '挑选整套',
                    palette: palette,
                    onTap: () => setState(() {
                      _channel = _MallChannel.suites;
                      settings = false;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 五槽位玉璃分组卡
              JadeGlassCard(
                radius: 20,
                child: Material(
                  color: Colors.transparent,
                  child: Column(
                    children: [
                      for (int k = 0; k < 5; k++) ...[
                        if (k > 0)
                          Divider(
                            height: 1,
                            indent: 66,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 4,
                          ),
                          leading: JadeGlassIconBox(
                            icon: _icons[k],
                            background: k.isEven
                                ? palette.emeraldTileBg
                                : palette.tealTileBg,
                            color: k.isEven
                                ? palette.accentIcon
                                : palette.tealIcon,
                            size: 38,
                            iconSize: 20,
                            radius: 12,
                          ),
                          title: Text(
                            slots[k],
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            '${ShopCatalog.pieceNameOf(draft[k], k)}${state.owns(draft[k], k) ? "" : " · 试用"}',
                            style: TextStyle(
                              color: state.owns(draft[k], k)
                                  ? palette.textSecondary
                                  : palette.accentIcon,
                              fontSize: 12,
                            ),
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: palette.textSecondary,
                            size: 21,
                          ),
                          onTap: () => choose(k),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // 减少动效玉璃开关卡
              JadeGlassCard(
                radius: 18,
                child: Material(
                  color: Colors.transparent,
                  child: ListenableBuilder(
                    listenable: AppEffectsController.instance,
                    builder: (context, _) => SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 2,
                      ),
                      activeThumbColor: Colors.white,
                      activeTrackColor: palette.accentIcon,
                      title: Text(
                        '减少动效',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '与全信动态特效开关联动',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      value: !AppEffectsController.instance.enabled,
                      onChanged: (v) => AppEffectsController.instance
                          .setEnabled(!v, ownerId: owner),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // 底部毛玻璃固定操作坞
        Container(
          padding: EdgeInsets.fromLTRB(
            14,
            10,
            14,
            MediaQuery.paddingOf(context).bottom + 10,
          ),
          decoration: BoxDecoration(
            color: palette.glassCardBg,
            border: Border(
              top: BorderSide(color: palette.glassCardBorder, width: 1),
            ),
          ),
          child: Row(
            children: [
              TextButton(
                onPressed: reset,
                style: TextButton.styleFrom(
                  foregroundColor: palette.textSecondary,
                ),
                child: const Text('恢复默认'),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => preview(draft),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.accentIcon,
                    side: BorderSide(color: palette.softChipBorder, width: 1.2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  child: const Text(
                    '预览',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: activeSpec.buttonGradient(palette.isDark),
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: activeSpec
                            .accent(palette.isDark)
                            .withValues(alpha: 0.28),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: FilledButton(
                    onPressed: apply,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: palette.isDark
                          ? activeSpec.deep
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                    child: Text(
                      state.canWear(draft) ? '应用' : '查看未购',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = shop;
    final palette = JadeGlassPalette.of(context);
    return ChatEffectStage(
      controller: _effectPreview,
      child: JadeGlassPageScaffold(
        title: settings ? '我的装扮' : '星贝商城',
      trailing: Material(
        color: palette.softChipBg,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: busy ? null : () => setState(() => settings = !settings),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            child: Text(
              settings ? '逛商城' : '我的装扮',
              style: TextStyle(
                color: palette.accentIcon,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: AbsorbPointer(
              absorbing: busy,
              child: error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: JadeGlassCard(
                          radius: 20,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.cloud_off_rounded,
                                color: palette.textSecondary,
                                size: 36,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: palette.textPrimary),
                              ),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: load,
                                child: const Text('重新加载'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : data == null
                  ? Center(
                      child: CircularProgressIndicator(
                        color: palette.accentIcon,
                      ),
                    )
                  : settings
                  ? outfit(data, palette)
                  : storeBody(data, palette),
            ),
          ),
          if (_notice != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 76,
              child: IgnorePointer(
                child: Center(
                  child: Material(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _notice!,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (busy)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                color: palette.accentIcon,
                backgroundColor: Colors.transparent,
                minHeight: 2.5,
              ),
            ),
        ],
      ),
    ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.palette,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final JadeGlassPalette palette;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Text(
                '$actionLabel ›',
                style: TextStyle(
                  color: palette.accentIcon,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OutfitChipAction extends StatelessWidget {
  const _OutfitChipAction({
    required this.label,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final JadeGlassPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.glassCardBg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.glassCardBorder),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: palette.accentIcon,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _TryOn extends StatelessWidget {
  const _TryOn({required this.look, required this.name, required this.cost});
  final List<int> look;
  final String name;
  final int cost;

  @override
  Widget build(BuildContext context) {
    final skin = ShopSkin(look);
    final mode = AppThemeController.instance.themeMode;
    final dark =
        isDarkLockedSuite(look.first) ||
        mode == ThemeMode.dark ||
        (mode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final theme = skin.apply(dark ? AppTheme.dark : AppTheme.light);

    return Theme(
      data: theme,
      child: Builder(
        builder: (themedCtx) {
          final palette = JadeGlassPalette.of(themedCtx);
          final spec = skin.spec;
          final wallSuite = look[1];
          final ambientSuite = wallSuite != 0 ? wallSuite : look[0];
          return TapSparkles(
            preview: look[4],
            child: JadeGlassPageScaffold(
              title: name,
              body: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: palette.pageBg,
                            border: Border.all(
                              color: palette.glassCardBorder,
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(24),
                            image: wallSuite == 0
                                ? null
                                : DecorationImage(
                                    image: wallImageProvider(wallSuite),
                                    fit: BoxFit.cover,
                                    filterQuality: FilterQuality.high,
                                    isAntiAlias: true,
                                    alignment: const Alignment(0, -.58),
                                  ),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (wallSuite == 0)
                                JadeAmbientBackdrop(
                                  palette: palette,
                                  intensity: 0.9,
                                )
                              else
                                ShopSuiteAmbientLayer(
                                  suite: ambientSuite,
                                  intensity: 0.9,
                                ),
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.28,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: const Text(
                                          '实时效果预览 · 轻触屏幕可体验点击特效',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Row(
                                        children: [
                                          const CircleAvatar(
                                            backgroundImage: AssetImage(
                                              'assets/images/star_shop/cat.webp',
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Flexible(
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 11,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: palette.glassCardBg,
                                                borderRadius:
                                                    const BorderRadius.only(
                                                      topLeft: Radius.circular(
                                                        18,
                                                      ),
                                                      topRight: Radius.circular(
                                                        18,
                                                      ),
                                                      bottomRight:
                                                          Radius.circular(18),
                                                      bottomLeft:
                                                          Radius.circular(5),
                                                    ),
                                                border: Border.all(
                                                  color:
                                                      palette.glassCardBorder,
                                                ),
                                              ),
                                              child: Text(
                                                '今天的风景好美呀',
                                                style: TextStyle(
                                                  color: palette.textPrimary,
                                                  fontSize: 15,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 18),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          Flexible(
                                            child: StyledBubble(
                                              style: look[2],
                                              child: const Text('下次一起去看看吧！'),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          DressedAvatar(
                                            style: look[3],
                                            child: const CircleAvatar(
                                              backgroundImage: AssetImage(
                                                'assets/images/star_shop/girl.webp',
                                              ),
                                            ),
                                          ),
                                        ],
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
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      12,
                      16,
                      MediaQuery.paddingOf(themedCtx).bottom + 12,
                    ),
                    decoration: BoxDecoration(
                      color: palette.glassCardBg,
                      border: Border(
                        top: BorderSide(color: palette.glassCardBorder),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          look.indexed
                              .map((v) => ShopCatalog.pieceNameOf(v.$2, v.$1))
                              .join(' · '),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            if (look[4] != 0)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: OutlinedButton(
                                  onPressed: () {
                                    if (!AppEffectsController
                                            .instance
                                            .enabled ||
                                        MediaQuery.disableAnimationsOf(
                                          themedCtx,
                                        )) {
                                      ScaffoldMessenger.of(
                                        themedCtx,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text('已开启减少动效'),
                                        ),
                                      );
                                    }
                                  },
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: palette.accentIcon,
                                    side: BorderSide(
                                      color: palette.softChipBorder,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  child: const Text('试按特效'),
                                ),
                              ),
                            Expanded(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: spec.buttonGradient(dark),
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: FilledButton(
                                  onPressed: () =>
                                      Navigator.pop(themedCtx, true),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    foregroundColor: dark
                                        ? spec.deep
                                        : Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  child: Text(
                                    cost == 0 ? '前往搭配' : '$cost 枚星贝 · 购买',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
