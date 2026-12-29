import 'dart:async';

import 'package:flutter_baidu_mapapi_base/flutter_baidu_mapapi_base.dart';
import 'package:flutter_baidu_mapapi_search/flutter_baidu_mapapi_search.dart';
import 'package:flutter_base/features/plans/route_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const stops = [
    (index: 0, lat: 32.0, lng: 118.7),
    (index: 2, lat: 32.1, lng: 118.8),
    (index: 3, lat: 32.2, lng: 118.9),
  ];
  final a = stops[0].point, b = stops[1].point, c = stops[2].point;
  const road = Road(1300, Duration(minutes: 30, seconds: 10), []);
  test('忽略隐藏、非法和缺失坐标，保留计划原编号', () {
    final valid = mappedStops([
      {'lat': 32, 'lng': 118.7},
      {'place': '未分享'},
      {'lat': 32.1, 'lng': 118.8},
      {'lat': 32.2, 'lng': 118.9},
      {'lat': 0, 'lng': 0},
      {'lat': -93, 'lng': 118},
      {'lat': double.nan, 'lng': 118},
      {'lat': 32, 'lng': double.infinity},
    ]);
    expect(valid, stops);
    expect(TripPlanner([]).total, isNull);
  });

  test('驾车拼接相邻道路，断点不画虚假连线', () {
    final parsed = Road.parse(
      BMFDrivingRouteLine(
        distance: 12000,
        duration: BMFTime(hours: 1, minutes: 2, seconds: 3),
        steps: [
          BMFDrivingStep(points: [a, b]),
          BMFDrivingStep(points: [b, c]),
          BMFDrivingStep(points: [a, b]),
        ],
      ),
    );
    expect(parsed.paths, [
      [a, b, c],
      [a, b],
    ]);
    expect(parsed.summary, '12.0 公里 · 约 1 小时 3 分钟');
  });

  test('步行、骑行和公交换乘均解析道路', () {
    final t = BMFTime(minutes: 5);
    for (final line in <BMFRouteLine>[
      BMFWalkingRouteLine(
        distance: 320,
        duration: t,
        steps: [
          BMFWalkingStep(points: [a, b]),
        ],
      ),
      BMFRidingRouteLine(
        distance: 320,
        duration: t,
        steps: [
          BMFRidingStep(points: [a, b]),
        ],
      ),
      BMFMassTransitRouteLine(
        distance: 320,
        duration: t,
        steps: [
          BMFMassTransitStep(
            steps: [
              BMFMassTransitSubStep(points: [a, b]),
            ],
          ),
        ],
      ),
    ]) {
      final route = Road.parse(line);
      expect(route.paths.single, [a, b]);
      expect(route.summary, '320 米 · 约 5 分钟');
    }
  });

  test('坐标或用时无效时不冒充真实路线', () {
    for (final line in [
      BMFDrivingRouteLine(
        distance: 500,
        duration: BMFTime(minutes: 5),
        steps: [],
      ),
      BMFDrivingRouteLine(
        distance: 500,
        duration: BMFTime(minutes: 5),
        steps: [
          BMFDrivingStep(points: [a, BMFCoordinate(0, 0)]),
        ],
      ),
      BMFDrivingRouteLine(
        distance: 500,
        duration: BMFTime(seconds: 0),
        steps: [
          BMFDrivingStep(points: [a, b]),
        ],
      ),
    ]) {
      expect(() => Road.parse(line), throwsFormatException);
    }
  });

  test('逐段切换与全程切换复用已经计算的路线', () async {
    final calls = <(int, TripMode)>[];
    final trip = TripPlanner(
      stops,
      lookup: (a, b, m) async {
        calls.add((a.index, m));
        return road;
      },
    );
    addTearDown(trip.dispose);
    await trip.calculate();
    expect(trip.total?.summary, '2.6 公里 · 约 1 小时 1 分钟');
    await trip.calculate(travel: TripMode.walking, leg: 1);
    expect(trip.mixed, isTrue);
    expect(trip.modeAt(0), TripMode.driving);
    expect(calls.last, (2, TripMode.walking));
    await trip.calculate(travel: TripMode.walking);
    expect(trip.mixed, isFalse);
    await trip.calculate(travel: TripMode.driving);
    expect(calls.length, 4);
  });

  test('单段失败保留已成功路线，隐藏合计，重试仅请求失败段', () async {
    var calls = 0;
    final trip = TripPlanner(
      stops,
      lookup: (a, b, m) async {
        if (++calls == 1) throw BMFSearchErrorCode.RESULT_NOT_FOUND;
        return road;
      },
    );
    addTearDown(trip.dispose);
    await trip.calculate();
    expect(trip.total, isNull);
    expect(trip.completed, 1);
    expect(trip.errors[0], contains('未找到路线'));
    await trip.calculate();
    expect(calls, 3);
    expect(trip.total?.meters, 2600);
  });

  test('快速切换丢弃过期请求结果，原生检索串行', () async {
    final gate = Completer<Road>();
    final started = Completer<void>();
    final calls = <TripMode>[];
    final trip = TripPlanner(
      stops,
      lookup: (a, b, m) async {
        calls.add(m);
        if (m == TripMode.driving) {
          started.complete();
          return gate.future;
        }
        return road;
      },
    );
    addTearDown(trip.dispose);
    final first = trip.calculate();
    await started.future;
    final next = trip.calculate(travel: TripMode.riding);
    expect(calls, [TripMode.driving]);
    gate.completeError(TimeoutException('old'));
    await Future.wait([first, next]);
    expect(calls, [TripMode.driving, TripMode.riding, TripMode.riding]);
    expect(trip.errors, isEmpty);
    expect(trip.total?.meters, 2600);
  });

  test('超时或鉴权失败不循环消耗后续站点额度', () async {
    for (final error in [
      TimeoutException('offline'),
      BMFSearchErrorCode.KEY_ERROR,
    ]) {
      var calls = 0;
      final trip = TripPlanner(
        stops,
        lookup: (a, b, m) async {
          calls++;
          throw error;
        },
      );
      await trip.calculate();
      expect(calls, 1);
      expect(trip.errors.length, 2);
      expect(trip.total, isNull);
      trip.dispose();
    }
  });

  test('骑行服务未开通时仍继续规划其他出行方式', () async {
    final trip = TripPlanner(
      stops,
      lookup: (a, b, mode) async {
        if (mode == TripMode.riding) {
          throw BMFSearchErrorCode.SERVER_NO_PERMISSIONS;
        }
        return road;
      },
    );
    addTearDown(trip.dispose);
    await trip.calculate(travel: TripMode.riding, leg: 0);
    expect(trip.errors[0], contains('未开通'));
    expect(trip.road(1), road);
    expect(trip.total, isNull);
  });

  test('相同地点不请求路线，退出页面后抛弃回调', () async {
    final gate = Completer<Road>();
    final trip = TripPlanner([
      stops[0],
      stops[0],
      stops[1],
    ], lookup: (a, b, m) => gate.future);
    final pending = trip.calculate();
    await Future<void>.delayed(Duration.zero);
    expect(trip.road(0)?.meters, 0);
    trip.dispose();
    gate.complete(road);
    await pending;
    expect(trip.road(1), isNull);
  });
}
