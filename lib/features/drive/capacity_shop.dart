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
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    return JadeGlassPageScaffold(
      title: '星贝扩容',
      trailing: IconButton(
        tooltip: '刷新容量',
        onPressed: busy ? null : refresh,
        icon: Icon(Icons.refresh_rounded, color: p.textPrimary),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
          children: [
            if (busy) LinearProgressIndicator(color: accent),
            if (error.isNotEmpty)
              JadeGlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Text(error, style: TextStyle(color: p.textPrimary)),
                    TextButton(
                      onPressed: busy ? null : refresh,
                      child: const Text('刷新容量和商品'),
                    ),
                  ],
                ),
              ),
            if (data != null) ...[
              JadeGlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        JadeGlassIconBox(
                          icon: Icons.cloud_done_outlined,
                          background: p.emeraldTileBg,
                          color: accent,
                          size: 46,
                          iconSize: 25,
                          radius: 15,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '当前总容量',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      sizeText(data['quota']),
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: p.textPrimary,
                      ),
                    ),
                    Text(
                      "基础 5 GB   ·   已扩容 ${data['extraGB']} GB",
                      style: TextStyle(color: p.textSecondary),
                    ),
                    Divider(height: 28, color: p.divider),
                    Text(
                      "可用星贝  ${data['balance']}",
                      style: TextStyle(
                        color: accent,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '永久扩容包',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "购买后立即生效，容量随账号同步，可累计增加 ${data['maxExtraGB']} GB。单个文件最大 5 GB。",
                style: TextStyle(height: 1.5, color: p.textSecondary),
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
                  child: productCard(item, data, p, accent),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget productCard(Data item, Data data, JadeGlassPalette p, Color accent) {
    final insufficient = data['balance'] < item['price'];
    final exceeds = data['extraGB'] + item['gb'] > data['maxExtraGB'];
    return JadeGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item['name'],
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                "+${item['gb']} GB",
                style: TextStyle(
                  color: accent,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                "${item['price']} 星贝",
                style: TextStyle(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy || exceeds || insufficient ? null : () => buy(item),
            child: Text(
              exceeds
                  ? '超过扩容上限'
                  : insufficient
                  ? '星贝不足'
                  : '立即扩容',
            ),
          ),
        ],
      ),
    );
  }
}
