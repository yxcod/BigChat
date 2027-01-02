part of 'plans.dart';

@visibleForTesting
({Future<void> Function() initialize, RoadLookup lookup})? planMapOverride;

const _modeIcon = {
  TripMode.driving: Icons.directions_car_rounded,
  TripMode.walking: Icons.directions_walk_rounded,
  TripMode.riding: Icons.directions_bike_rounded,
  TripMode.transit: Icons.directions_transit_rounded,
};

class _PlanMap extends StatefulWidget {
  const _PlanMap(this.nodes, this.select, this.trip, {super.key});
  final TripPlanner trip;
  final List<PlanData> nodes;
  final void Function(int) select;
  @override
  State<_PlanMap> createState() => _PlanMapState();
}

class _PlanMapState extends State<_PlanMap> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  late final trip = widget.trip;
  bool? ready;
  bool fullscreen = false;
  final mapKey = GlobalKey<_RoadCanvasState>();
  @override
  void initState() {
    super.initState();
    if (trip.stops.isNotEmpty) _start();
  }

  Future<void> _start() async {
    try {
      await (planMapOverride?.initialize() ?? _baidu.initializeForRoute())
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() => ready = true);
      if (trip.completed < trip.count) unawaited(trip.calculate());
    } catch (_) {
      if (mounted) setState(() => ready = false);
    }
  }

  @override
  void dispose() {
    trip.cancelPending();
    super.dispose();
  }

  Future<void> expand() async {
    setState(() => fullscreen = true);
    final selected = await _push<int>(context, _FullRoute(trip, widget.nodes));
    if (!mounted) return;
    setState(() => fullscreen = false);
    if (selected != null) widget.select(selected);
  }

  Future<void> change(int i) async {
    final chosen = await showAppSheet<TripMode>(
      context: context,
      builder: (c) => AppSheet(
        title: Text(
          '第 ${trip.stops[i].index + 1} → ${trip.stops[i + 1].index + 1} 站',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final mode in TripMode.values)
              ListTile(
                leading: Icon(_modeIcon[mode]),
                title: Text(mode.label),
                trailing: trip.modeAt(i) == mode
                    ? const Icon(Icons.check_circle)
                    : null,
                onTap: () => Navigator.pop(c, mode),
              ),
          ],
        ),
      ),
    );
    if (mounted && chosen != null) await trip.calculate(travel: chosen, leg: i);
  }

  Widget station(int j) {
    final i = trip.stops[j].index, n = widget.nodes[i], prev = j - 1;
    final gap = j > 0 && i != trip.stops[prev].index + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (j > 0 && ready == true)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
            child: Row(
              children: [
                Material(
                  color: _p(context).softChipBg,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: _p(context).softChipBorder,
                      width: 0.9,
                    ),
                  ),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => change(prev),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _modeIcon[trip.modeAt(prev)],
                            size: 15,
                            color: _p(context).accentIcon,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${trip.modeAt(prev).label} ▾',
                            style: TextStyle(
                              color: _p(context).accentIcon,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _small(
                    context,
                    '${gap ? "跳过无坐标站点 · " : ""}${trip.road(prev)?.summary ?? trip.errors[prev] ?? "正在规划…"}',
                  ),
                ),
              ],
            ),
          ),
        JadeGlassCard(
          radius: 18,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => widget.select(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: _stopColor(context, n),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _place(n),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _p(context).textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_status(n)} · ${n["title"]}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _p(context).textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (ready == true || j > 0) const SizedBox(width: 8),
                    if (ready == true)
                      Tooltip(
                        message: '地图定位',
                        child: Material(
                          color: _p(context).softChipBg,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              final state = mapKey.currentState;
                              if (state != null) {
                                Scrollable.ensureVisible(
                                  state.context,
                                  alignment: .15,
                                  duration: const Duration(milliseconds: 260),
                                );
                                state.focus(trip.stops[j].point);
                              }
                            },
                            child: SizedBox(
                              width: 34,
                              height: 34,
                              child: Icon(
                                Icons.place_outlined,
                                size: 18,
                                color: _p(context).accentIcon,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (ready == true && j > 0) const SizedBox(width: 6),
                    if (j > 0)
                      Tooltip(
                        message: '从上一站出发',
                        child: Material(
                          color: _p(context).softChipBg,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _directions(
                              context,
                              widget.nodes[trip.stops[prev].index],
                              n,
                            ),
                            child: SizedBox(
                              width: 34,
                              height: 34,
                              child: Icon(
                                Icons.directions_rounded,
                                size: 18,
                                color: _p(context).accentIcon,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (trip.stops.isEmpty) {
      return _card(_small(context, '暂无可见坐标。创建节点时选择「从百度地图选点」，即可生成路线。'));
    }
    return ListenableBuilder(
      listenable: trip,
      builder: (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (ready == null)
            const LinearProgressIndicator()
          else if (ready == false) ...[
            _small(c, '百度地图暂时无法显示，以下为站点示意图。'),
            _RoutePlot(widget.nodes, true, widget.select),
            TextButton.icon(
              onPressed: () {
                setState(() => ready = null);
                _start();
              },
              icon: const Icon(Icons.refresh),
              label: const Text('重新加载百度地图'),
            ),
          ] else ...[
            if (trip.count > 0) _TravelBar(trip),
            if (!fullscreen)
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  height: 302,
                  child: _RoadCanvas(
                    trip,
                    widget.nodes,
                    widget.select,
                    key: mapKey,
                    failed: () {
                      if (mounted) setState(() => ready = false);
                    },
                    expand: expand,
                  ),
                ),
              )
            else
              const SizedBox(height: 302),
            const SizedBox(height: 8),
            _small(c, '百度地图根据已选站点规划路线。点击站标查看详情，点击定位才获取当前位置。'),
          ],
          if (trip.stops.length != widget.nodes.length) ...[
            _gap,
            _small(
              c,
              '${widget.nodes.length - trip.stops.length} 站没有可见坐标，仅展示已选点的行程。',
            ),
          ],
          if (trip.count == 0) _small(c, '至少需要两个地图选点才能规划路线。'),
          _gap,
          for (int i = 0; i < trip.stops.length; i++) station(i),
        ],
      ),
    );
  }
}

String _place(PlanData n) => (n['place'] as String?)?.trim().isNotEmpty == true
    ? n['place']
    : n['title'];
Color _stopColor(BuildContext c, PlanData n) => switch (n['status']) {
  'done' => const Color(0xff11805c),
  'late' => const Color(0xffbd570c),
  'miss' => const Color(0xff697480),
  _ => Color.lerp(_p(c).accentIcon, Colors.black, .22)!,
};

class _TravelBar extends StatelessWidget {
  const _TravelBar(this.trip);
  final TripPlanner trip;
  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final skin = ShopSkin.of(c);
    final accent = skin.spec.accent(p.isDark);
    final accentEnd = p.isDark
        ? skin.spec.accentEndDark
        : skin.spec.accentEndLight;
    final done = trip.completed + trip.errors.length == trip.count;
    final total = trip.total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: p.glassCardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.glassCardBorder, width: 1),
            boxShadow: [
              BoxShadow(
                color: p.glassShadow,
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              for (final mode in TripMode.values)
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final selected = !trip.mixed && trip.mode == mode;
                      return Semantics(
                        key: ValueKey('travel_mode_${mode.label}'),
                        button: true,
                        selected: selected,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          decoration: BoxDecoration(
                            gradient: selected
                                ? LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [accent, accentEnd],
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: accent.withValues(alpha: 0.28),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : const [],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                if (!selected) trip.calculate(travel: mode);
                              },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _modeIcon[mode],
                                    size: 15,
                                    color: selected
                                        ? Colors.white
                                        : p.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      mode.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w600,
                                        color: selected
                                            ? Colors.white
                                            : p.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                total != null
                    ? '${trip.mixed ? "混合出行" : "行程合计"} · ${total.summary}'
                    : done
                    ? '已规划 ${trip.completed}/${trip.count} 段，部分路线不可用'
                    : '正在规划 ${trip.completed}/${trip.count} 段…',
                style: TextStyle(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
            ),
            if (done && total == null)
              TextButton(
                onPressed: () => trip.calculate(),
                child: const Text('重试'),
              ),
          ],
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _FullRoute extends StatelessWidget {
  const _FullRoute(this.trip, this.nodes);
  final TripPlanner trip;
  final List<PlanData> nodes;
  @override
  Widget build(BuildContext c) => JadeGlassPageScaffold(
    title: '地图路线',
    onBack: () => Navigator.pop(c),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: trip,
        builder: (c, _) => Column(
          children: [
            if (trip.count > 0)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(c).height * .32,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: _TravelBar(trip),
                ),
              ),
            Expanded(
              child: _RoadCanvas(
                trip,
                nodes,
                (i) => Navigator.pop(c, i),
                failed: () {
                  if (c.mounted) {
                    Navigator.pop(c);
                    _tip(c, '地图加载超时，请稍后重试');
                  }
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RoadCanvas extends StatefulWidget {
  const _RoadCanvas(
    this.trip,
    this.nodes,
    this.select, {
    super.key,
    required this.failed,
    this.expand,
    this.onPoi,
  });
  final TripPlanner trip;
  final List<PlanData> nodes;
  final void Function(int) select;
  final VoidCallback failed;
  final VoidCallback? expand;
  final ValueChanged<BMFMapPoi>? onPoi;

  @override
  State<_RoadCanvas> createState() => _RoadCanvasState();
}

class _RoadCanvasState extends State<_RoadCanvas> {
  BMFMapController? controller;
  late final Timer timeout;
  bool loaded = false, locating = false, syncing = false, pending = false;
  bool initialFit = false, finalFit = false;
  final drawn = <int, (Road, Color, List<BMFPolyline>)>{};
  List<BMFMarker> markers = [];
  List<(String, Color, StopPoint)> labels = [];
  BMFMarker? own;

  @override
  void initState() {
    super.initState();
    timeout = Timer(const Duration(seconds: 16), () {
      if (mounted && !loaded) widget.failed();
    });
  }

  @override
  void dispose() {
    timeout.cancel();
    controller
      ?..setMapDidLoadCallback(callback: () {})
      ..setMapDidFinishedRenderCallback(callback: (_) {})
      ..setMapClickedMarkerCallback(callback: (_) {})
      ..setMapOnClickedMapPoiCallback(callback: (_) {});
    super.dispose();
  }

  void created(BMFMapController map) {
    if (!mounted) return;
    controller = map;
    map.setMapDidLoadCallback(callback: load);
    map.setMapDidFinishedRenderCallback(
      callback: (ok) {
        if (ok) load();
      },
    );
    map.setMapClickedMarkerCallback(
      callback: (marker) {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        final j = markers.indexWhere((m) => m.id == marker.id);
        if (j >= 0) widget.select(widget.trip.stops[j].index);
      },
    );
    map.setMapOnClickedMapPoiCallback(
      callback: (poi) {
        if (!mounted || poi.text?.isNotEmpty != true) return;
        if (widget.onPoi != null) {
          widget.onPoi!(poi);
        } else {
          _tip(context, poi.text!);
        }
      },
    );
  }

  void load() {
    if (!mounted || loaded) return;
    timeout.cancel();
    setState(() => loaded = true);
    sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    scheduleSync();
  }

  @override
  void didUpdateWidget(_RoadCanvas old) {
    super.didUpdateWidget(old);
    scheduleSync();
  }

  void scheduleSync() {
    if (loaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) sync();
      });
    }
  }

  // One native overlay update at a time. A route can finish while pins render.
  Future<void> sync() async {
    pending = true;
    if (syncing) return;
    syncing = true;
    try {
      while (mounted && pending) {
        pending = false;
        await draw(controller!);
      }
    } catch (_) {
      if (mounted) widget.failed();
    } finally {
      syncing = false;
    }
  }

  Future<void> draw(BMFMapController map) async {
    final trip = widget.trip;
    final color = _p(context).accentIcon;
    final next = [
      for (final stop in trip.stops)
        (
          _place(widget.nodes[stop.index]),
          _stopColor(context, widget.nodes[stop.index]),
          stop,
        ),
    ];
    if (next.length != labels.length ||
        next.indexed.any((e) => e.$2 != labels[e.$1])) {
      final pins = <BMFMarker>[];
      final scale = pinScale;
      for (final (j, stop) in trip.stops.indexed) {
        final (name, tint, _) = next[j];
        final data = await _pin(
          '${stop.index + 1}',
          next.length <= 6 ? name : '',
          tint,
          scale,
        );
        if (!mounted) return;
        pins.add(
          BMFMarker.iconData(
            position: stop.point,
            iconData: data,
            title: name,
            rotation: 0,
            identifier: 'station-${stop.index}',
            canShowCallout: false,
          ),
        );
      }
      if (markers.isNotEmpty) await map.removeMarkers(markers);
      if (!mounted) return;
      markers = pins;
      if (!await map.addMarkers(pins)) throw StateError('无法标记站点');
      labels = next;
    }
    for (int i = 0; mounted && i < trip.count; i++) {
      final road = trip.road(i);
      final last = drawn[i];
      if (last != null) {
        if (last.$1 == road && last.$2 == color) continue;
        for (final line in last.$3) {
          if (!mounted) return;
          await map.removeOverlay(line.id);
        }
        drawn.remove(i);
      }
      if (road == null) continue;
      final lines = <BMFPolyline>[];
      for (final path in road.paths) {
        if (!mounted) return;
        final line = BMFPolyline.colorline(
          coordinates: path,
          strokerColor: color,
          width: 6,
          dottedLine: false,
          clickable: false,
        );
        if (!await map.addPolyline(line)) throw StateError('无法绘制路线');
        lines.add(line);
      }
      drawn[i] = (road, color, lines);
    }
    if (!mounted || pending) return;
    final done = trip.completed + trip.errors.length == trip.count;
    if (!initialFit || done && !finalFit) {
      initialFit = true;
      finalFit = done;
      await fit();
    }
  }

  double get pinScale => Theme.of(context).platform == TargetPlatform.iOS
      ? 1.0
      : MediaQuery.devicePixelRatioOf(context);

  Future<void> focus(BMFCoordinate point) async {
    if (!loaded) return;
    try {
      await controller!.setZoomTo(16);
      if (mounted) await controller!.setCenterCoordinate(point, true);
    } catch (_) {
      if (mounted) _tip(context, '请稍后重新定位');
    }
  }

  Future<void> fit() async {
    if (!loaded) return;
    final trip = widget.trip;
    final first = trip.stops.first;
    var north = first.lat,
        south = first.lat,
        east = first.lng,
        west = first.lng;
    void include(BMFCoordinate p) {
      north = math.max(north, p.latitude);
      south = math.min(south, p.latitude);
      east = math.max(east, p.longitude);
      west = math.min(west, p.longitude);
    }

    for (final stop in trip.stops) {
      include(stop.point);
    }
    for (int i = 0; i < trip.count; i++) {
      for (final path in trip.road(i)?.paths ?? const <List<BMFCoordinate>>[]) {
        path.forEach(include);
      }
    }
    if (north == south && west == east) return focus(first.point);
    try {
      await controller!.setVisibleMapRectWithPadding(
        visibleMapBounds: BMFCoordinateBounds(
          northeast: BMFCoordinate(north + .0003, east + .0003),
          southwest: BMFCoordinate(south - .0003, west - .0003),
        ),
        insets: const EdgeInsets.fromLTRB(66, 56, 82, 36) * pinScale,
        animated: false,
      );
    } catch (_) {
      if (mounted) _tip(context, '可双指缩放查看路线');
    }
  }

  Future<void> locate() async {
    if (locating || !loaded) return;
    setState(() => locating = true);
    try {
      final place = await AppLocationService().locate(
        upload: false,
        resolveAddress: false,
      );
      if (!mounted) return;
      final p = await BMFCalculateUtils.coordConvert(
        coordinate: BMFCoordinate(place.latitude, place.longitude),
        fromType: BMF_COORD_TYPE.GPS,
        toType: BMF_COORD_TYPE.BD09LL,
      );
      if (!mounted) return;
      if (p == null || p.latitude == 0 || p.longitude == 0) {
        throw StateError('定位不可用');
      }
      final data = await _pin('我', '', const Color(0xff2563eb), pinScale);
      if (!mounted) return;
      if (own != null) await controller!.removeMarkers([own!]);
      if (!mounted) return;
      own = BMFMarker.iconData(
        position: p,
        iconData: data,
        identifier: 'my-position',
        rotation: 0,
        canShowCallout: false,
      );
      await controller!.addMarkers([own!]);
      if (mounted) await focus(p);
    } on LocationSharingDisabledException catch (e) {
      if (mounted) _tip(context, e.toString());
    } catch (_) {
      if (mounted) _tip(context, '无法获取当前位置，请检查系统定位和应用权限');
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  @override
  Widget build(BuildContext c) => Stack(
    fit: StackFit.expand,
    children: [
      BMFMapWidget(
        mapOptions: BMFMapOptions(
          center: widget.trip.stops.first.point,
          zoomLevel: 15,
          buildingsEnabled: true,
          showMapPoi: true,
          showZoomControl: false,
        ),
        onBMFMapCreated: created,
      ),
      if (!loaded)
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: LinearProgressIndicator(),
        ),
      Positioned(
        top: 10,
        right: 10,
        child: Material(
          elevation: 3,
          borderRadius: BorderRadius.circular(18),
          color: Theme.of(c).colorScheme.surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.expand != null)
                IconButton(
                  tooltip: '全屏查看',
                  onPressed: widget.expand,
                  icon: const Icon(Icons.fullscreen_rounded),
                ),
              IconButton(
                tooltip: '查看全程',
                onPressed: loaded ? fit : null,
                icon: const Icon(Icons.fit_screen_rounded),
              ),
              IconButton(
                tooltip: '定位到我',
                onPressed: loaded && !locating ? locate : null,
                icon: locating
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location_rounded),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

// iOS decodes raw images in points. Android markers use physical pixels.
Future<Uint8List> _pin(
  String number,
  String name,
  Color tint,
  double scale,
) async {
  TextPainter text(String value, Color color) => TextPainter(
    text: TextSpan(
      text: value,
      style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w700),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: 86);
  final title = text(name, const Color(0xff182025)),
      index = text(number, Colors.white);
  final width = name.isEmpty ? 36.0 : 48 + title.width.ceilToDouble();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  final shape = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2, 2, width - 4, 32),
        const Radius.circular(16),
      ),
    )
    ..moveTo(width / 2 - 6, 32)
    ..lineTo(width / 2, 41)
    ..lineTo(width / 2 + 6, 32)
    ..close();
  canvas.drawShadow(shape, Colors.black54, 2, true);
  canvas.drawPath(shape, Paint()..color = Colors.white);
  canvas.drawCircle(const Offset(18, 18), 13, Paint()..color = tint);
  index.paint(canvas, Offset(18 - index.width / 2, 18 - index.height / 2));
  if (name.isNotEmpty) title.paint(canvas, Offset(36, 18 - title.height / 2));
  index.dispose();
  title.dispose();
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (width * scale).ceil(),
    (42 * scale).ceil(),
  );
  picture.dispose();
  try {
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    image.dispose();
  }
}

class _PreviewPoi extends StatefulWidget {
  const _PreviewPoi(this.hit);
  final BMFPoiInfo hit;
  @override
  State<_PreviewPoi> createState() => _PreviewPoiState();
}

class _PreviewPoiState extends State<_PreviewPoi> {
  late String name = widget.hit.name!;
  late BMFCoordinate point = widget.hit.pt!;
  PlanData get node => {
    'place': name,
    'lat': point.latitude,
    'lng': point.longitude,
  };
  late TripPlanner trip = TripPlanner(mappedStops([node]));
  bool failed = false;
  @override
  void dispose() {
    trip.dispose();
    super.dispose();
  }

  void choose(BMFMapPoi poi) {
    final p = poi.pt;
    if (p == null || poi.text?.trim().isNotEmpty != true) return;
    final stops = mappedStops([
      {'lat': p.latitude, 'lng': p.longitude},
    ]);
    if (stops.isEmpty) return;
    setState(() {
      name = poi.text!.trim();
      point = p;
      trip.dispose();
      trip = TripPlanner(stops);
    });
  }

  @override
  Widget build(BuildContext c) => JadeGlassPageScaffold(
    title: '确认地点',
    onBack: () => Navigator.pop(c),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: failed || trip.stops.isEmpty
                ? Center(child: _small(c, '地图暂不可用，可返回搜索列表选择地点。'))
                : _RoadCanvas(
                    trip,
                    [node],
                    (_) {},
                    failed: () {
                      if (mounted) setState(() => failed = true);
                    },
                    onPoi: choose,
                  ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(c).height * .4,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: _p(c).textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _small(
                    c,
                    '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}  ·  百度坐标',
                  ),
                  if (!failed) _small(c, '点击地图中的建筑或商家名称可改选地点。'),
                  _gap,
                  _button(
                    c,
                    '使用这个地点',
                    Icons.check_rounded,
                    trip.stops.isEmpty ? null : () => Navigator.pop(c, node),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
