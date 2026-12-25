import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_base/features/points/emerald_art.dart';
import 'package:flutter_base/features/points/point_gift.dart';
import 'package:flutter_base/features/points/points_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('私聊切换快捷分值，服务器确认后开盒并只返回一条消息', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    final pending = Completer<PointData>();
    final requests = <PointData>[];
    PointData? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () async {
              result = await composePoints(
                ctx,
                target: 'u2',
                name: '林夏',
                group: false,
                api: (body) async {
                  if (body['op'] == 'balance') return {'balance': 999};
                  requests.add(body);
                  return pending.future;
                },
              );
            },
            child: const Text('打开'),
          ),
        ),
      ),
    );
    await t.tap(find.text('打开'));
    await t.pumpAndSettle();
    await t.tap(find.text('18'));
    await t.pumpAndSettle();
    expect(find.text('981'), findsOneWidget);
    await t.tap(find.text('88'));
    await t.pumpAndSettle();
    expect(find.text('911'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '生日快乐');
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(requests, isEmpty);
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    await t.tap(find.text('确认发出'));
    await t.pumpAndSettle();
    expect(find.text('正在提交…'), findsOneWidget);
    expect(t.widget<EmeraldArt>(find.byType(EmeraldArt)).sent, isFalse);
    await t.tap(find.byType(FilledButton));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(requests.single, {
      'op': 'send',
      'target': 'u2',
      'amount': 88,
      'mode': 'direct',
      'note': '生日快乐',
      'shares': 1,
      'key': isNotEmpty,
    });
    pending.complete({
      'message': {'msgId': 7},
    });
    await t.pump();
    await t.pump(); // Start the ticker on the first frame after the response.
    await t.pump(const Duration(milliseconds: 350));
    final art = t.widget<EmeraldArt>(find.byType(EmeraldArt));
    expect(art.sent, isTrue);
    expect(art.clock.value, inExclusiveRange(0, 1));
    expect(result, isNull);
    await t.pumpAndSettle();
    expect(result, {'msgId': 7});
    expect(find.text('打开'), findsOneWidget);
  });

  testWidgets('群聊窄屏深色大字，键盘收起保留份数，减少动态效果时直接返回', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    PointData? result;
    final requests = <PointData>[];
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: const TextScaler.linear(1.6),
          ),
          child: child!,
        ),
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () async {
              result = await composePoints(
                ctx,
                target: '3',
                name: '外出旅行的朋友们',
                group: true,
                api: (q) async {
                  if (q['op'] == 'balance') return {'balance': 999};
                  requests.add(q);
                  return {
                    'message': {'msgId': 4},
                  };
                },
              );
            },
            child: const Text('打开'),
          ),
        ),
      ),
    );
    await t.tap(find.text('打开'));
    await t.pumpAndSettle();
    final art = find.byType(EmeraldArt);
    expect(t.widget<EmeraldArt>(art).clock.value, 0);
    await t.ensureVisible(find.byTooltip('增加份数'));
    await t.tap(find.byTooltip('增加份数'));
    await t.pumpAndSettle();
    expect(
      t.widget<TextField>(find.byType(TextField).first).controller!.text,
      '2',
    );
    await t.enterText(find.byType(TextField).at(1), '168');
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    expect(t.getSize(art).height, 0);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(t.getSize(art).height, greaterThan(0));
    await t.tap(find.text('发出福袋'));
    await t.pumpAndSettle();
    await t.tap(find.text('确认发出'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(requests.single['shares'], 2);
    expect(requests.single['mode'], 'random');
    expect(result, {'msgId': 4});
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
