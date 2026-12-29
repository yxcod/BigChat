part of 'plans.dart';

final _baidu = BaiduPoiSearchClient();

class _PointSearch extends StatefulWidget {
  final String initial;
  const _PointSearch(this.initial);
  @override
  State<_PointSearch> createState() => _SearchState();
}

class _SearchState extends State<_PointSearch> {
  final city = TextEditingController();
  late final word = TextEditingController(text: widget.initial);
  List<BMFPoiInfo> hits = [];
  bool busy = false;
  String? message;
  @override
  void dispose() {
    city.dispose();
    word.dispose();
    super.dispose();
  }

  Future<void> search() async {
    if (busy) return;
    if (city.text.trim().isEmpty || word.text.trim().isEmpty) {
      _tip(context, '请填写城市和地点');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      message = null;
      hits = [];
    });
    try {
      await _baidu.initializeForRoute();
      final results = await runBaiduSearch(() async {
        final pending = Completer<List<BMFPoiInfo>>();
        final searcher = BMFPoiCitySearch();
        searcher.onGetPoiCitySearchResult(
          callback: (result, code) {
            if (pending.isCompleted) return;
            if (code == BMFSearchErrorCode.PERMISSION_UNFINISHED) {
              pending.completeError(BaiduSearchPending('百度地图正在初始化'));
              return;
            }
            pending.complete([
              for (final item in result.poiInfoList ?? <BMFPoiInfo>[])
                if (item.pt != null && item.name?.isNotEmpty == true) item,
            ]);
          },
        );
        if (!await searcher.poiCitySearch(
          BMFPoiCitySearchOption(
            city: city.text.trim(),
            keyword: word.text.trim(),
            isCityLimit: true,
          ),
        )) {
          throw BaiduSearchPending('检索未启动');
        }
        return pending.future.timeout(const Duration(seconds: 10));
      });
      if (mounted) {
        setState(() {
          hits = results;
          if (hits.isEmpty) message = '未找到地点，请更换关键词或检查地图服务';
        });
      }
    } catch (_) {
      message = '暂时无法获取地点，请重试或返回手动填写';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => _page('地图选点', [
    _card(
      Column(
        children: [
          TextField(
            controller: city,
            decoration: _inputDecoration(
              c,
              label: '城市',
              hint: '例如，南京',
              icon: Icons.location_city_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: word,
            decoration: _inputDecoration(
              c,
              label: '地点名称',
              hint: '例如，玄武湖',
              icon: Icons.place_outlined,
            ),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => search(),
          ),
          _gap,
          _small(c, '搜索词将发送至百度地图，不需要获取当前位置。'),
          _gap,
          _button(
            c,
            busy ? '正在搜索…' : '搜索地点',
            Icons.search,
            busy ? null : search,
          ),
        ],
      ),
    ),
    _gap,
    if (message != null) _small(c, message!),
    if (hits.isNotEmpty) _small(c, '点击地点直接选择，点右侧地图图标可预览或改选附近地点。'),
    for (final h in hits) ...[
      JadeGlassCard(
        child: ListTile(
          leading: _planIconBadge(
            c,
            Icons.place_outlined,
            themedKind: ShopThemedIconKind.nearby,
            size: 38,
            iconSize: 19,
          ),
          title: Text(h.name!),
          subtitle: Text(h.address ?? ''),
          trailing: IconButton(
            tooltip: '在地图上选点',
            icon: Icon(Icons.map_outlined, color: _p(c).accentIcon),
            onPressed: () async {
              final result = await _push<PlanData>(c, _PreviewPoi(h));
              if (c.mounted && result != null) Navigator.pop(c, result);
            },
          ),
          onTap: () => Navigator.pop(c, <String, dynamic>{
            'place': h.name,
            'lat': h.pt!.latitude,
            'lng': h.pt!.longitude,
          }),
        ),
      ),
      _gap,
    ],
  ]);
}

Future<void> _directions(BuildContext c, PlanData from, PlanData to) async {
  final type = await showAppSheet<BMFOpenRouteType>(
    context: c,
    builder: (ctx) => AppSheet(
      title: const Text('百度地图路线'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${from["place"]} → ${to["place"]}'),
          _gap,
          _small(ctx, '将起终点发送给百度地图，查看实际道路与预计用时。'),
          for (final item in {
            '步行': BMFOpenRouteType.WalkingRoute,
            '驾车': BMFOpenRouteType.DrivingRoute,
            '公交': BMFOpenRouteType.TransitRoute,
          }.entries)
            ListTile(
              title: Text(item.key),
              trailing: const Icon(Icons.north_east),
              onTap: () => Navigator.pop(ctx, item.value),
            ),
        ],
      ),
    ),
  );
  if (type == null || !c.mounted) return;
  try {
    await _baidu.initializeForRoute();
    BMFCoordinate point(PlanData n) => BMFCoordinate(
      (n['lat'] as num).toDouble(),
      (n['lng'] as num).toDouble(),
    );
    final result = await BMFOpenMapUtils.openBaiduMapRoute(
      BMFOpenRouteOption(
        startCoord: point(from),
        endCoord: point(to),
        startName: from['place'],
        endName: to['place'],
        routeType: type,
        isSupportWeb: true,
      ),
    );
    if (result != BMFOpenErrorCode.NO_ERROR &&
        result != BMFOpenErrorCode.WEB_MAP) {
      throw StateError('unavailable');
    }
  } catch (_) {
    if (c.mounted) _tip(c, '无法打开路线，请检查百度地图和网络');
  }
}

class _RoutePlot extends StatelessWidget {
  final List<PlanData> nodes;
  final bool geo;
  final void Function(int) select;
  const _RoutePlot(this.nodes, this.geo, this.select);
  @override
  Widget build(BuildContext c) {
    final indices = [
      for (int i = 0; i < nodes.length; i++)
        if (!geo || mappedStops([nodes[i]]).isNotEmpty) i,
    ];
    if (indices.isEmpty) {
      return _card(_small(c, '暂无可见坐标。创建节点时选择「从百度地图选点」，即可生成路线。'));
    }
    final skin = ShopSkin.of(c);
    final h = geo ? 250.0 : math.max(220.0, indices.length * 88.0);
    final points = [
      for (final i in indices)
        Offset(
          (nodes[i]['lng'] ?? 0).toDouble(),
          -(nodes[i]['lat'] ?? 0).toDouble(),
        ),
    ];
    final xs = points.map((e) => e.dx), ys = points.map((e) => e.dy);
    final left = xs.reduce(math.min), top = ys.reduce(math.min);
    final dx = xs.reduce(math.max) - left, dy = ys.reduce(math.max) - top;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: h,
            child: LayoutBuilder(
              builder: (_, box) {
                final w = box.maxWidth;
                final scale = math.min(
                  (w - 70) / math.max(dx, 0.00001),
                  (h - 72) / math.max(dy, 0.00001),
                );
                final path = [
                  for (int j = 0; j < indices.length; j++)
                    geo
                        ? Offset(
                            w / 2 + (points[j].dx - left - dx / 2) * scale,
                            h / 2 + (points[j].dy - top - dy / 2) * scale,
                          )
                        : Offset(w * (j.isEven ? 0.28 : 0.72), 44.0 + j * 88),
                ];
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Image(
                      image: skin.suite == 0
                          ? AssetImage(
                              geo
                                  ? 'assets/images/profile/jade_mist.webp'
                                  : 'assets/images/profile/coast.webp',
                            )
                          : wallImageProvider(skin.suite),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          ColoredBox(color: skin.spec.deep),
                    ),
                    ColoredBox(color: skin.spec.deep.withValues(alpha: .48)),
                    CustomPaint(painter: _Line(path, geo, skin.spec.highlight)),
                    for (int j = 0; j < indices.length; j++)
                      Positioned(
                        left: path[j].dx - 23,
                        top: path[j].dy - 23,
                        width: 46,
                        height: 46,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: skin.spec.highlight.withValues(
                                  alpha: nodes[indices[j]]['status'] == 'done'
                                      ? 0.58
                                      : 0.36,
                                ),
                                blurRadius: 12,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Material(
                            shape: CircleBorder(
                              side: BorderSide(
                                color: nodes[indices[j]]['status'] == 'done'
                                    ? skin.spec.highlight
                                    : Colors.white,
                                width: 2.2,
                              ),
                            ),
                            color: nodes[indices[j]]['status'] == 'done'
                                ? skin.spec.balanceGradient.first
                                : Colors.white,
                            elevation: 4,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => select(indices[j]),
                              child: Center(
                                child: nodes[indices[j]]['status'] == 'done'
                                    ? const Icon(
                                        Icons.done_rounded,
                                        color: Colors.white,
                                        size: 21,
                                      )
                                    : Text(
                                        '${indices[j] + 1}',
                                        style: TextStyle(
                                          color: skin.spec.deep,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (!geo)
                      for (int j = 0; j < indices.length; j++)
                        Positioned(
                          left: j.isEven ? w * .28 + 30 : 12,
                          right: j.isEven ? 12 : w * .28 + 30,
                          top: path[j].dy - 20,
                          child: GestureDetector(
                            onTap: () => select(j),
                            child: Align(
                              alignment: j.isEven
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.36),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: skin.spec.highlight.withValues(
                                      alpha: 0.42,
                                    ),
                                    width: 0.85,
                                  ),
                                ),
                                child: Text(
                                  nodes[j]['title'],
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: j.isEven
                                      ? TextAlign.left
                                      : TextAlign.right,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                );
              },
            ),
          ),
        ),
        _gap,
        if (geo) ...[_small(c, '按选点坐标连线，非实际道路。未选点的节点已跳过。'), _gap],
      ],
    );
  }
}

class _Line extends CustomPainter {
  final List<Offset> path;
  final bool geo;
  final Color color;
  _Line(this.path, this.geo, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color;
    final p = Path()..moveTo(path.first.dx, path.first.dy);
    for (int i = 1; i < path.length; i++) {
      final a = path[i - 1], b = path[i];
      if (geo) {
        p.lineTo(b.dx, b.dy);
      } else {
        p.cubicTo(a.dx, a.dy + 62, b.dx, b.dy - 62, b.dx, b.dy);
      }
    }
    for (final m in p.computeMetrics()) {
      for (double x = 0; x < m.length; x += 11) {
        canvas.drawPath(m.extractPath(x, x + 5), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(_Line old) => true;
}
