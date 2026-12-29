import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_effects_controller.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/spark/spark_model.dart';
import 'package:flutter_base/features/spark/spark_store.dart';
import 'package:flutter_base/features/spark/spark_widgets.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
    GlobalUtil().userName = 'alice';
    GlobalUtil().token = 'tok_test';
    SparkStore.apiOverride = null;
    SparkStore.instance.clear();
  });

  tearDown(() {
    SparkStore.apiOverride = null;
    SparkStore.instance.clear();
  });

  test('Spark progression & avalanche decay thresholds match spec', () {
    expect(FriendSpark.levelForDays(0), 0);
    expect(FriendSpark.levelForDays(1), 1);
    expect(FriendSpark.levelForDays(2), 1);
    expect(FriendSpark.levelForDays(3), 2);
    expect(FriendSpark.levelForDays(7), 3);
    expect(FriendSpark.levelForDays(18), 4);
    expect(FriendSpark.levelForDays(45), 5);
    expect(FriendSpark.levelForDays(100), 6);

    expect(FriendSpark.decayDropForMissedDays(0), 0);
    expect(FriendSpark.decayDropForMissedDays(1), 1);
    expect(FriendSpark.decayDropForMissedDays(2), 3);
    expect(FriendSpark.decayDropForMissedDays(3), 6);
    expect(FriendSpark.decayDropForMissedDays(5), 6);
  });

  test('SparkStore syncAll, detail, stoke, and cold-start local cache restore', () async {
    SparkStore.apiOverride = (payload) async {
      final op = payload['op'];
      if (op == 'list') {
        return {
          'code': 100,
          'sparks': [
            {
              'peer': 'bob',
              'level': 4,
              'days': 22,
              'bestDays': 25,
              'state': 'active',
              'renewedToday': true,
              'iSpokeToday': true,
              'peerSpokeToday': true,
              'stokeTotal': 3,
            },
          ],
        };
      }
      if (op == 'stoke') {
        return {
          'code': 100,
          'alreadyStoked': false,
          'spark': {
            'peer': 'bob',
            'level': 4,
            'days': 22,
            'bestDays': 25,
            'state': 'active',
            'renewedToday': true,
            'iStokedToday': true,
            'stokeTotal': 4,
          },
        };
      }
      return {'code': 400};
    };

    await SparkStore.instance.syncAll(force: true);
    final bob = SparkStore.instance.of('bob');
    expect(bob, isNotNull);
    expect(bob!.level, 4);
    expect(bob.days, 22);
    expect(bob.unlocksDualSpaceEntrance, isTrue);

    final (ok, already, _) = await SparkStore.instance.stokeSpace('bob');
    expect(ok, isTrue);
    expect(already, isFalse);
    expect(SparkStore.instance.of('bob')!.stokeTotal, 4);
    expect(SparkStore.instance.of('bob')!.iStokedToday, isTrue);

    // Cold-start cache restore works with zero network.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    SparkStore.apiOverride = null;
    SparkStore.instance.clear();
    expect(SparkStore.instance.of('bob'), isNull);
    SparkStore.instance.restoreCachedForCurrentUser();
    expect(SparkStore.instance.of('bob')?.level, 4);
    expect(SparkStore.instance.of('bob')?.stokeTotal, 4);
  });

  testWidgets('All 8 theme suites render Spark badges, detail sheet, and celebration overlays cleanly', (t) async {
    AppEffectsController.instance.setLocalEnabled(true);
    const sampleSpark = FriendSpark(
      peer: 'bob',
      level: 6,
      days: 128,
      bestDays: 128,
      state: 'active',
      renewedToday: true,
      stokeTotal: 9,
    );
    const warnSpark = FriendSpark(
      peer: 'carol',
      level: 4,
      days: 22,
      bestDays: 22,
      state: 'warn',
    );
    const decayedSpark = FriendSpark(
      peer: 'dave',
      level: 3,
      days: 7,
      bestDays: 22,
      state: 'decayed',
      missedDays: 1,
      decayedFrom: 4,
      nextDrop: 2,
    );

    for (int suite = 0; suite <= 7; suite++) {
      final skin = ShopSkin(List.filled(5, suite));
      await t.pumpWidget(
        MaterialApp(
          theme: skin.apply(suite.isEven ? AppTheme.dark : AppTheme.light),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SparkMiniBadge(spark: sampleSpark, skinOverride: skin),
                  SparkMiniBadge(spark: warnSpark, skinOverride: skin),
                  SparkMiniBadge(spark: decayedSpark, skinOverride: skin),
                  SparkHeaderCapsule(
                    spark: sampleSpark,
                    skinOverride: skin,
                    onTap: () => showSparkDetailSheet(
                      ctx,
                      spark: decayedSpark,
                      peerName: 'Dave',
                      onSendReminder: () {},
                    ),
                  ),
                  SparkSpaceBondBanner(
                    spark: sampleSpark,
                    skinOverride: skin,
                    onStoke: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
    }

    // Verify SparkDetailSheet opens and shows decay rule text.
    await t.tap(find.byType(SparkHeaderCapsule));
    await t.pumpAndSettle();
    expect(find.textContaining('断聊 1 天降 1 级'), findsOneWidget);
    expect(t.takeException(), isNull);
    Navigator.of(t.element(find.textContaining('断聊 1 天降 1 级'))).pop();
    await t.pumpAndSettle();

    // Verify all celebration overlays play cleanly to completion.
    for (final kind in const ['ignited', 'renewed', 'levelUp', 'dualEntrance', 'stoke']) {
      var done = false;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SparkCelebrationOverlay(
              event: SparkRealtimeEvent(
                kind: kind,
                peer: 'bob',
                spark: sampleSpark,
                prevLevel: 5,
              ),
              onCompleted: () => done = true,
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.byKey(ValueKey('spark_celebration_$kind')), findsOneWidget);
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(done, isTrue);
      expect(t.takeException(), isNull);
    }
  });
}
