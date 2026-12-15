import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPModel/TPFkModel.dart';
import 'package:treeperks/TPTool/TPAdManger.dart';
import 'package:treeperks/TPTool/TPFKManger.dart';
import 'package:treeperks/TPTool/TPGameProgress.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TPGameProgress progress;

  setUpAll(() async => progress = await TPGameProgress.load());

  test('Loads first prizes, time intervals, reward thresholds and tasks', () {
    expect(progress.firstAdPrize, 22.86);
    expect(progress.firstApplePrize, 3);
    expect(progress.firstGoldPrize, 1);
    expect(progress.notificationPrize, 5);
    expect(progress.bubbleInterval, const Duration(minutes: 30));
    expect(progress.birdInterval, const Duration(minutes: 2));
    expect(progress.birdChestCount, 3);
    expect(progress.hasEnoughWheelSymbols(2), isFalse);
    expect(progress.hasEnoughWheelSymbols(3), isTrue);
    expect(progress.withdrawalTasks.single.title, 'quiz');
    expect(progress.withdrawalTasks.single.data, 10);
  });

  test('Interstitial tiers honor boundary and percentage rules', () {
    expect(progress.interstitialProbability(50), 0);
    expect(progress.interstitialProbability(50.01), 50);
    expect(progress.interstitialProbability(75), 80);
    expect(progress.interstitialProbability(99), 80);
    expect(progress.interstitialProbability(99.01), 100);
    expect(progress.interstitialProbability(500), 100);
    expect(progress.shouldShowInterstitial(75, random: _FixedRoll(79)), isTrue);
    expect(
      progress.shouldShowInterstitial(75, random: _FixedRoll(80)),
      isFalse,
    );
  });

  test('Matches prizes by dollars, decimal apple counts and rank', () {
    final low = _FixedRoll(0);
    expect(progress.moneyPrize(50, random: low), 5);
    expect(progress.moneyPrize(95, random: low), isNull);
    expect(progress.moneyPrize(90.43, random: low, useNextTierInGaps: true), 2);
    expect(
      progress.moneyPrize(99, random: low, useNextTierInGaps: true),
      isNull,
    );
    expect(progress.rankMoneyPrize(24, random: low), 8);
    expect(progress.rankMoneyPrize(99, random: low), 2);
    expect(progress.rankMoneyPrize(999.75, random: low), 2);
    expect(progress.applePrize(5, random: low), 1.5);
    expect(progress.applePrize(8.5, random: low), isNull);
    expect(progress.applePrize(8.5, random: low, useNextTierInGaps: true), 0.1);
    expect(progress.applePrize(9.99, random: low), 0.01);
    expect(progress.goldPrize(4.8, random: low), 0.05);
    expect(progress.goldPrize(5, random: low), 0);
    expect(progress.queueFirstPoint(random: _FixedRoll(3)), 8);
    expect(progress.cutInAdvance(30, random: low), 5);
    expect(progress.cutInAdvance(50, random: low), 3);
    expect(progress.cutInAdvance(100, random: low), 1);
    expect(progress.cutInAdvance(2, random: low), 1);
  });

  test('The previous short-close flag no longer blocks ads', () async {
    final local = TPLocalProvider.instance;
    final risk = TPFKManger();
    final originalModel = risk.fkModel;
    addTearDown(() => risk.fkModel = originalModel);
    risk.fkModel = TPFkModel()
      ..ui.behavior = 1
      ..behavior.wrong_deem_ad_more = 90;
    SharedPreferences.setMockInitialValues({
      local.tp_fk_ad_short_closeName: true,
    });

    expect(await risk.tp_checkUser(), isFalse);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(local.tp_fk_ad_short_showName, true);
    expect(await risk.tp_checkUser(), isTrue);
  });

  testWidgets('The ad gateway skips _int at the current cash balance of zero', (
    tester,
  ) async {
    final local = TPLocalProvider.instance;
    SharedPreferences.setMockInitialValues({
      local.tp_dolas_numberName: 0.0,
      local.tp_dolas_old_numberName: 105.0,
    });
    await local.init();
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));

    final cacheResults = <bool>[];
    final closeResults = <bool>[];
    await TPPigAds().tp_showAd(
      tester.element(find.byType(Scaffold)),
      '_int',
      onCacheResponse: cacheResults.add,
      adDidClosed: closeResults.add,
    );
    await tester.pump();

    expect(cacheResults, [false]);
    expect(closeResults, isEmpty);
  });
}

class _FixedRoll implements Random {
  _FixedRoll(this.value);

  final int value;

  @override
  int nextInt(int max) {
    expect(value, inInclusiveRange(0, max - 1));
    return value;
  }

  @override
  bool nextBool() => throw UnsupportedError('The sampler only uses nextInt');

  @override
  double nextDouble() =>
      throw UnsupportedError('The sampler only uses nextInt');
}
