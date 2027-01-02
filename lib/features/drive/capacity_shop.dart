part of 'drive.dart';

class _CapacityShop extends StatefulWidget {
  const _CapacityShop({required this.owner, required this.onQuota});
  final String owner;
  final ValueChanged<int> onQuota;
  @override
  State<_CapacityShop> createState() => _CapacityShopState();
}

class _CapacityShopState extends State<_CapacityShop> {
  Data? state;
  String error = '';
  bool busy = false;
  final session = GlobalUtil().token;
  bool get current =>
      mounted && _me == widget.owner && GlobalUtil().token == session;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  void accept(Data result) {
    if (!current) return;
    widget.onQuota(result['quota'] as int);
    setState(() {
      state = result;
      error = '';
    });
  }

  Future<void> refresh() async {
    if (busy || !current) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      accept(await callDrive(widget.owner, 'capacityShop'));
    } catch (e) {
      if (mounted) {
        setState(() {
          state = null;
          error = errorText(e);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> buy(Data product) async {
    final snapshot = state;
    if (busy || !current || snapshot == null) return;
    final price = product['price'] as int;
    final gb = product['gb'] as int;
    final after = (snapshot['quota'] as int) + gb * 1024 * 1024 * 1024;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppDialog(
        title: const Text('确认购买云盘空间？'),
        content: Text(
          "${product['name']} · 永久增加 $gb GB\n购买后总容量 ${sizeText(after)}\n扣除 $price 星贝，剩余 ${snapshot['balance'] - price} 星贝。\n\n可重复购买，每次确认都会扣款。",
        ),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('确认购买'),
          ),
        ],
      ),
    );
    if (confirmed != true || !current || busy || state != snapshot) return;
    setState(() => busy = true);
    try {
      final result = await _requestDrive(widget.owner, 'capacityBuy', {
        'sku': product['sku'],
        'revision': product['revision'],
        'beforeGB': snapshot['extraGB'],
        'request': DriveQueue.requestId(),
      });
      if (!mounted || !current) return;
      if (result['code'] == 100) {
        accept(result);
        tip(context, '扩容成功，当前总容量 ${sizeText(result["quota"])}');
      } else {
        setState(() {
          state = null;
          error = switch (result['code']) {
            409 => '商品或容量已变化，请刷新后重新确认。',
            422 => '可用星贝不足，请刷新余额。',
            423 => '手势验证已过期，请重新进入私人云盘。',
            454 => '已达到扩容上限。',
            _ => '未能确认订单，请先刷新容量并核对星贝流水。',
          };
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          state = null;
          error = '未能确认订单，请先刷新容量并核对星贝流水，避免重复购买。';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final data = state;
    final products = (data?['products'] as List? ?? const []).cast<Data>();
    final skin = ShopSkin.of(context);
    final accent = skin.spec.accent(p.isDark);
    final accentEnd = p.isDark
        ? skin.spec.accentEndDark
        : skin.spec.accentEndLight;
    final extraGB = (data?['extraGB'] as int?) ?? 0;
    final maxExtraGB = max(1, (data?['maxExtraGB'] as int?) ?? 1);
    final progress = (extraGB / maxExtraGB).clamp(0.0, 1.0);

    return JadeGlassPageScaffold(
      title: '星贝扩容',
      trailing: Tooltip(
        message: '刷新容量',
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: p.glassCardBg,
            shape: BoxShape.circle,
            border: Border.all(color: p.glassCardBorder, width: 1),
            boxShadow: [
              BoxShadow(
                color: p.glassShadow,
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: busy ? null : refresh,
              child: Icon(
                Icons.refresh_rounded,
                size: 19,
                color: busy
                    ? p.textSecondary.withValues(alpha: 0.45)
                    : p.textPrimary,
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
          children: [
            if (busy)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    color: accent,
                    backgroundColor: p.divider,
                  ),
                ),
              ),
            if (error.isNotEmpty)
              JadeGlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Text(error, style: TextStyle(color: p.textPrimary)),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: busy ? null : refresh,
                      child: const Text('刷新容量和商品'),
                    ),
                  ],
                ),
              ),
            if (data != null) ...[
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.alphaBlend(
                        accent.withValues(alpha: p.isDark ? 0.20 : 0.12),
                        p.glassCardBg,
                      ),
                      Color.alphaBlend(
                        accentEnd.withValues(alpha: p.isDark ? 0.14 : 0.08),
                        p.glassCardBg,
                      ),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: accent.withValues(alpha: p.isDark ? 0.34 : 0.26),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: p.glassShadow,
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        JadeGlassIconBox(
                          icon: Icons.cloud_done_outlined,
                          background: p.emeraldTileBg,
                          color: accent,
                          size: 42,
                          iconSize: 22,
                          radius: 13,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '当前总容量',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                sizeText(data['quota']),
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: p.textPrimary,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? const Color(0x2E3B2C12)
                            : Colors.white.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.38),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: Color(0xFFD97706),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              "可用星贝 ${data['balance']}",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.isDark
                                    ? const Color(0xFFFCD34D)
                                    : const Color(0xFFB45309),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: SizedBox(
                        height: 8,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(
                              color: p.isDark
                                  ? Colors.white.withValues(alpha: 0.10)
                                  : Colors.black.withValues(alpha: 0.06),
                            ),
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: progress.clamp(0.06, 1.0),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [accent, accentEnd],
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          "基础 5 GB · 已扩容 $extraGB GB",
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          "扩容上限 ${data['maxExtraGB']} GB",
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '永久扩容包',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "购买后立即生效，容量随账号同步，可累计增加 ${data['maxExtraGB']} GB。单个文件最大 5 GB。",
                style: TextStyle(
                  height: 1.5,
                  fontSize: 13,
                  color: p.textSecondary,
                ),
              ),
              if (products.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Text(
                    '暂无在售扩容包',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.textSecondary),
                  ),
                ),
              for (final item in products)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: productCard(item, data, p, accent, accentEnd),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget productCard(
    Data item,
    Data data,
    JadeGlassPalette p,
    Color accent,
    Color accentEnd,
  ) {
    final insufficient = data['balance'] < item['price'];
    final exceeds = data['extraGB'] + item['gb'] > data['maxExtraGB'];
    final disabled = busy || exceeds || insufficient;
    final label = exceeds
        ? '超过扩容上限'
        : insufficient
        ? '星贝不足'
        : '立即扩容';
    return JadeGlassCard(
      radius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item['name'],
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Text(
                "+${item['gb']} GB",
                style: TextStyle(
                  color: accent,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: p.softChipBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  "${item['price']} 星贝",
                  style: TextStyle(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: disabled
                    ? [p.slateTileBg, p.slateTileBg]
                    : [accent, accentEnd],
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: disabled
                  ? const []
                  : [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: FilledButton(
              onPressed: disabled ? null : () => buy(item),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.white,
                disabledForegroundColor: p.textSecondary,
                minimumSize: const Size(double.infinity, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
