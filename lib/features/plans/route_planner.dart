import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_baidu_mapapi_base/flutter_baidu_mapapi_base.dart';
import 'package:flutter_baidu_mapapi_search/flutter_baidu_mapapi_search.dart';
import '../nearby/data/baidu_poi_search_client.dart';

enum TripMode {
  driving('驾车'),
  walking('步行'),
  riding('骑行'),
  transit('公交');

  const TripMode(this.label);
  final String label;
}

typedef StopPoint = ({int index, double lat, double lng});

extension StopCoordinate on StopPoint {
  BMFCoordinate get point => BMFCoordinate(lat, lng);
}

bool _valid(num lat, num lng) =>
    lat.abs() <= 90 && lng.abs() <= 180 && (lat != 0 || lng != 0);

List<StopPoint> mappedStops(List<Map<String, dynamic>> nodes) => [
  for (final (i, node) in nodes.indexed)
    if (node case {'lat': num lat, 'lng': num lng} when _valid(lat, lng))
      (index: i, lat: lat.toDouble(), lng: lng.toDouble()),
];

class Road {
  final int meters;
  final Duration duration;
  final List<List<BMFCoordinate>> paths;
  const Road(this.meters, this.duration, this.paths);

  String get summary {
    final distance = meters < 1000
        ? '$meters 米'
        : '${(meters / 1000).toStringAsFixed(1)} 公里';
    final minutes = (duration.inSeconds / 60).ceil();
    final time = minutes < 60
        ? '$minutes 分钟'
        : '${minutes ~/ 60} 小时${minutes % 60 == 0 ? "" : " ${minutes % 60} 分钟"}';
    return '$distance · 约 $time';
  }

  factory Road.parse(BMFRouteLine line) {
    final t = line.duration;
    final distance = line.distance;
    if (distance == null || distance < 0 || t == null) {
      throw const FormatException();
    }
    final duration = Duration(
      days: t.dates ?? 0,
      hours: t.hours ?? 0,
      minutes: t.minutes ?? 0,
      seconds: t.seconds ?? 0,
    );
    if (duration.isNegative || distance > 0 && duration.inSeconds == 0) {
      throw const FormatException();
    }
    final Iterable<BMFRouteStep> steps = switch (line) {
      BMFDrivingRouteLine l => l.steps ?? [],
      BMFWalkingRouteLine l => l.steps ?? [],
      BMFRidingRouteLine l => l.steps ?? [],
      BMFMassTransitRouteLine l => [
        for (final group in l.steps ?? <BMFMassTransitStep>[]) ...?group.steps,
      ],
      _ => throw const FormatException(),
    };
    // Do not draw straight bridges over gaps in the provider's geometry.
    final paths = <List<BMFCoordinate>>[];
    for (final step in steps) {
      final points = step.points;
      if (points == null ||
          points.length < 2 ||
          points.any((p) => !_valid(p.latitude, p.longitude))) {
        continue;
      }
      if (paths.isNotEmpty &&
          paths.last.last.latitude == points.first.latitude &&
          paths.last.last.longitude == points.first.longitude) {
        paths.last.addAll(points.skip(1));
      } else {
        paths.add([...points]);
      }
    }
    if (paths.isEmpty) throw const FormatException();
    return Road(distance, duration, paths);
  }
}

typedef RoadLookup =
    Future<Road> Function(StopPoint from, StopPoint to, TripMode mode);

class TripPlanner extends ChangeNotifier {
  TripPlanner(this.stops, {RoadLookup? lookup}) : _lookup = lookup ?? _query;
  final List<StopPoint> stops;
  bool matches(List<StopPoint> other) => listEquals(stops, other);
  final RoadLookup _lookup;
  final Map<(int, TripMode), Road> _cache = {};
  final Map<int, TripMode> _modes = {};
  final Map<int, String> errors = {};
  int _version = 0;
  TripMode mode = TripMode.driving;
  TripMode modeAt(int i) => _modes[i] ?? mode;
  Road? road(int i) => _cache[(i, modeAt(i))];
  int get count => stops.isEmpty ? 0 : stops.length - 1;
  int get completed => [
    for (int i = 0; i < count; i++)
      if (road(i) != null) i,
  ].length;
  bool get mixed => _modes.isNotEmpty;
  Road? get total {
    if (count == 0 || completed != count) return null;
    var meters = 0, time = Duration.zero;
    for (int i = 0; i < count; i++) {
      meters += road(i)!.meters;
      time += road(i)!.duration;
    }
    return Road(meters, time, const []);
  }

  // The plugin maintains one callback per route kind across all Flutter pages.
  static Future<void> _tail = Future.value();
  Future<void> calculate({TripMode? travel, int? leg}) async {
    final version = ++_version;
    if (travel != null) {
      if (leg == null) {
        _modes.clear();
        mode = travel;
      } else if (travel == mode) {
        _modes.remove(leg);
      } else {
        _modes[leg] = travel;
      }
    }
    errors.clear();
    notifyListeners();
    for (int i = 0; i < count; i++) {
      if (version != _version) return;
      if (road(i) != null || errors.containsKey(i)) continue;
      final a = stops[i], b = stops[i + 1], kind = modeAt(i);
      if (a.lat == b.lat && a.lng == b.lng) {
        _cache[(i, kind)] = const Road(0, Duration.zero, []);
        notifyListeners();
        continue;
      }
      _tail = _tail.then((_) async {
        if (version != _version || road(i) != null) return;
        try {
          final road = await _lookup(a, b, kind);
          if (version == _version) _cache[(i, kind)] = road;
        } catch (e) {
          if (version != _version) return;
          final label = switch (e) {
            BMFSearchErrorCode.KEY_ERROR ||
            BMFSearchErrorCode.PERMISSION_UNFINISHED ||
            BaiduSearchPending() => '路线服务鉴权未通过',
            BMFSearchErrorCode.NETWOKR_ERROR ||
            BMFSearchErrorCode.NETWOKR_TIMEOUT => '网络不可用，请稍后重试',
            BMFSearchErrorCode.SERVER_NO_PERMISSIONS ||
            BMFSearchErrorCode.SERVER_NO_ADVANCED_PERMISSIONS => '未开通该路线服务',
            BMFSearchErrorCode.NOT_SUPPORT_BUS ||
            BMFSearchErrorCode.NOT_SUPPORT_BUS_2CITY => '该路段不支持公交',
            BMFSearchErrorCode.BIKE_ROUTE_DISTANCE_LIMIT => '超出骑行规划距离',
            BMFSearchErrorCode.ST_EN_TOO_NEAR => '两站相距太近',
            BMFSearchErrorCode.RESULT_NOT_FOUND => '未找到路线，请切换方式',
            TimeoutException() => '路线查询超时',
            _ => '暂时无法获取路线',
          };
          errors[i] = label;
          final global =
              e is TimeoutException ||
              e == BMFSearchErrorCode.KEY_ERROR ||
              e == BMFSearchErrorCode.NETWOKR_ERROR ||
              e == BMFSearchErrorCode.NETWOKR_TIMEOUT ||
              e == BMFSearchErrorCode.PERMISSION_UNFINISHED ||
              e is BaiduSearchPending;
          if (global ||
              e == BMFSearchErrorCode.SERVER_NO_PERMISSIONS ||
              e == BMFSearchErrorCode.SERVER_NO_ADVANCED_PERMISSIONS) {
            for (int j = i + 1; j < count; j++) {
              if (road(j) == null && (global || modeAt(j) == kind)) {
                errors[j] = label;
              }
            }
          }
        }
        if (version == _version) notifyListeners();
      });
      await _tail;
      if (errors.length + completed == count) break;
    }
  }

  void cancelPending() {
    _version++;
  }

  @override
  void dispose() {
    cancelPending();
    super.dispose();
  }
}

Future<Road> _query(StopPoint a, StopPoint b, TripMode mode) async {
  final from = BMFPlanNode(pt: a.point), to = BMFPlanNode(pt: b.point);
  return runBaiduSearch(() async {
    final response = Completer<Road>();
    void finish(BMFRouteLine? line, BMFSearchErrorCode code) {
      if (response.isCompleted) return;
      if (code == BMFSearchErrorCode.PERMISSION_UNFINISHED) {
        response.completeError(BaiduSearchPending('路线服务初始化中'));
      } else if (code != BMFSearchErrorCode.NO_ERROR || line == null) {
        response.completeError(code);
      } else {
        try {
          // An expired native callback may arrive after a later request started.
          // Reject clearly unrelated endpoints, allowing for road snapping.
          bool unrelated(BMFCoordinate? p, StopPoint stop) =>
              p != null &&
              _valid(p.latitude, p.longitude) &&
              ((p.latitude - stop.lat).abs() > .05 ||
                  (p.longitude - stop.lng).abs() > .05);
          if (unrelated(line.starting?.location, a) ||
              unrelated(line.terminal?.location, b)) {
            return;
          }
          response.complete(Road.parse(line));
        } catch (e) {
          response.completeError(e);
        }
      }
    }

    final Future<bool> request;
    switch (mode) {
      case TripMode.driving:
        final client = BMFDrivingRouteSearch();
        client.onGetDrivingRouteSearchResult(
          callback: (r, e) => finish(r.routes?.firstOrNull, e),
        );
        request = client.dringRouteSearch(
          BMFDrivingRoutePlanOption(from: from, to: to),
        );
      case TripMode.walking:
        final client = BMFWalkingRouteSearch();
        client.onGetWalkingRouteSearchResult(
          callback: (r, e) => finish(r.routes?.firstOrNull, e),
        );
        request = client.walkingRouteSearch(
          BMFWalkingRoutePlanOption(from: from, to: to),
        );
      case TripMode.riding:
        final client = BMFRidingRouteSearch();
        client.onGetRidingRouteSearchResult(
          callback: (r, e) => finish(r.routes?.firstOrNull, e),
        );
        request = client.ridingRouteSearch(
          BMFRidingRoutePlanOption(from: from, to: to),
        );
      case TripMode.transit:
        final client = BMFMassTransitRouteSearch();
        client.onGetMassTransitRouteSearchResult(
          callback: (r, e) => finish(r.routes?.firstOrNull, e),
        );
        request = client.massTransitRouteSearch(
          BMFMassTransitRoutePlanOption(from: from, to: to, pageCapacity: 1),
        );
    }
    return Future.wait<Object>([
          request.then((ok) {
            if (!ok) throw BaiduSearchPending('路线检索未启动');
            return ok;
          }),
          response.future,
        ], eagerError: true)
        .timeout(const Duration(seconds: 12))
        .then((values) => values.last as Road);
  });
}
