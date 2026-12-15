import 'dart:math';

import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPDialog/TPEventDialogs.dart';
import 'package:treeperks/TPDialog/TPRewardDialogs.dart';
import 'package:treeperks/TPMainVC/TPDiceArtwork.dart';
import 'package:treeperks/TPMainVC/TPDicePage.dart';
import 'package:treeperks/TPMainVC/TPDicePlayfield.dart';
import 'package:treeperks/TPTool/TPAdManger.dart';
import 'package:treeperks/TPTool/TPDiceProgress.dart';
import 'package:treeperks/TPTool/TPGameProgress.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';
import 'package:treeperks/TPTool/TPPaymentConfig.dart';

final _throwButton = find.byKey(const ValueKey('tp-dice-throw'));

Future<void> _openDice(
  WidgetTester tester, {
  VoidCallback? onQuiz,
  Size viewport = const Size(375, 812),
  Random? random,
}) async {
  await tester.binding.setSurfaceSize(viewport);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TPDicePage(onQuiz: onQuiz, random: random),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (viewport, scroll) in [
    (const Size(375, 812), false),
    (const Size(430, 650), true),
  ]) {
    testWidgets('Empty dice panel follows the wheel at $viewport', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        TPDiceProgress.storageKey: ['0', '4', '1', '0', '0'],
      });
      var openedQuiz = 0;
      await _openDice(tester, viewport: viewport, onQuiz: () => openedQuiz++);
      expect(find.byKey(const ValueKey('tp-dice-home')), findsNothing);

      final wheel = find.byKey(const ValueKey('tp-dice-board-wheel'));
      final panel = find.byKey(const ValueKey('tp-dice-empty-panel'));
      final wheelBeforeScroll = tester.getCenter(wheel);
      if (scroll) {
        await tester.ensureVisible(_throwButton);
        await tester.pumpAndSettle();
        expect(tester.getCenter(wheel).dy, lessThan(wheelBeforeScroll.dy));
      }

      await tester.tap(_throwButton);
      await tester.pumpAndSettle();
      expect(find.text('Not enough dice to roll'), findsOneWidget);
      final expectedCenter = tester.getCenter(wheel);
      expect((tester.getCenter(panel) - expectedCenter).distance, lessThan(.5));
      expect(openedQuiz, 0);

      await tester.tap(find.bySemanticsLabel('Find it'));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(openedQuiz, 1);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getStringList(TPDiceProgress.storageKey), [
        '0',
        '4',
        '1',
        '0',
        '0',
      ]);
    });
  }

  for (final (stage, level, cash) in [
    (TPHomeStage.cash, 0, 12.0),
    (TPHomeStage.redApple, 1, 99.0),
    (TPHomeStage.goldApple, 2, 99.0),
  ]) {
    testWidgets('Dice tiles and wheel use configured ${stage.name} rewards', (
      tester,
    ) async {
      final local = TPLocalProvider.instance;
      SharedPreferences.setMockInitialValues({
        local.tp_pig_levelName: level,
        local.tp_dolas_numberName: cash,
      });
      await _openDice(tester);

      final config = await TPGameProgress.load();
      final board = tester.widget<TPDiceBoard>(find.byType(TPDiceBoard));
      final face = tester.widget<TPDiceFortuneFace>(
        find.byKey(const ValueKey('tp-dice-board-wheel')),
      );
      final rewardAsset =
          TPHomeProgress.appleAsset(stage) ??
          'assets/image/dice/tp_dice_tile_money.png';
      expect(board.rewardAsset, rewardAsset);
      expect(face.rewardAsset, rewardAsset);
      expect(board.wheelThreshold, config.wheelSymbolCount);
      expect(board.wheelTiles, hasLength(3));
      expect(board.rewardLabels.whereType<String>(), hasLength(9));
      expect(face.rewardLabels.whereType<String>(), hasLength(6));
      expect([
        for (final (index, label) in board.rewardLabels.indexed)
          if (label == null) index,
      ], unorderedEquals(board.wheelTiles));

      final labels = [
        ...board.rewardLabels,
        ...face.rewardLabels,
      ].whereType<String>();
      if (stage == TPHomeStage.cash) {
        for (final label in labels) {
          expect(label, startsWith(r'$'));
          expect(double.parse(label.substring(1)), inInclusiveRange(8, 12));
        }
      } else {
        final firstPrize = stage == TPHomeStage.redApple
            ? config.firstApplePrize
            : config.firstGoldPrize;
        expect(
          labels,
          everyElement(TPHomeProgress.rewardLabel(stage, firstPrize)),
        );
      }
      expect(TPDiceProgress.instance.throwsLeft, TPDiceProgress.initialThrows);
    });
  }

  for (final (stage, level, collected, minimum, maximum) in [
    (TPHomeStage.redApple, 1, 10.0, 0.10, 0.20),
    (TPHomeStage.goldApple, 2, 5.0, 0.05, 0.10),
    (TPHomeStage.withdrawal, 1, 3.0, 0.0, 0.0),
  ]) {
    testWidgets('Dice shows configured ${stage.name} apples at the limit', (
      tester,
    ) async {
      final local = TPLocalProvider.instance;
      SharedPreferences.setMockInitialValues({
        local.tp_pig_levelName: level,
        local.tp_dolas_numberName: 99.0,
        local.tp_pig_level_indexName: collected,
        local.tp_tx_ing_statusName: stage == TPHomeStage.withdrawal,
      });
      await _openDice(tester);

      final board = tester.widget<TPDiceBoard>(find.byType(TPDiceBoard));
      final face = tester.widget<TPDiceFortuneFace>(
        find.byKey(const ValueKey('tp-dice-board-wheel')),
      );
      final rewardAsset = TPHomeProgress.appleAsset(
        stage == TPHomeStage.withdrawal ? TPHomeStage.redApple : stage,
      );
      expect(board.rewardAsset, rewardAsset);
      expect(face.rewardAsset, rewardAsset);
      expect(board.rewardLabels.whereType<String>(), hasLength(9));
      expect(face.rewardLabels, hasLength(6));

      void expectPrizeLabel(String? label) {
        if (stage == TPHomeStage.withdrawal) {
          expect(label, '0');
        } else {
          expect(label, startsWith('+'));
          expect(double.tryParse(label!), inInclusiveRange(minimum, maximum));
        }
      }

      for (final (index, label) in board.rewardLabels.indexed) {
        if (board.wheelTiles.contains(index)) {
          expect(label, isNull);
        } else {
          expectPrizeLabel(label);
          expect(
            find.descendant(
              of: find.byKey(ValueKey('tp-dice-tile-$index')),
              matching: find.text(label!, findRichText: true),
            ),
            findsOneWidget,
          );
        }
      }
      face.rewardLabels.forEach(expectPrizeLabel);
    });
  }

  testWidgets('A red apple tile settles once both below and at the cap', (
    tester,
  ) async {
    final local = TPLocalProvider.instance;
    SharedPreferences.setMockInitialValues({
      local.tp_pig_levelName: 1,
      local.tp_dolas_numberName: 99.75,
      local.tp_pig_level_indexName: 9.95,
      TPDiceProgress.storageKey: ['2', '0', '0', '0', '0'],
    });
    final preferences = await SharedPreferences.getInstance();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final ads = TPPigAds();
    const cloudX = MethodChannel('cloudx_flutter_sdk');
    final messenger = tester.binding.defaultBinaryMessenger;
    var shown = 0;
    messenger.setMockMethodCallHandler(cloudX, (call) async {
      if (call.method == 'showRewarded') shown++;
      return switch (call.method) {
        'isInitialized' => false,
        'initialize' => {'success': true},
        'isRewardedReady' => true,
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(cloudX, null));
    expect((await CloudX.initialize(appKey: 'test')).success, isTrue);
    ads.preloadForLaunch('cloudx', interstitial: false);
    final adId = ads.psPigAdModel!.rv
        .firstWhere((ad) => ad.platform == 'cloudx')
        .unitId;
    Future<void> sendRewardedEvent(String event) async {
      await messenger.handlePlatformMessage(
        cloudX.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('OnRewarded${event}Event', {
            'adUnitId': adId,
            'ad': {'adUnitId': adId, 'adFormat': 'rewarded', 'revenue': .01},
          }),
        ),
        (_) {},
      );
      await tester.pump();
    }

    await _openDice(tester, random: _RollTwo());
    final offer = find.byType(TPAppleRewardDialog);
    final earnings = find.byType(TPEarningsAnimation);
    final board = find.byType(TPDiceBoard);
    for (final (tile, priorCount) in [(2, 9.95), (4, 10.0)]) {
      await sendRewardedEvent('Loaded');
      final label = tester.widget<TPDiceBoard>(board).rewardLabels[tile];
      await tester.tap(_throwButton);
      await tester.pumpAndSettle();
      final popup = tester.widget<TPAppleRewardDialog>(offer);
      expect(popup.stage, TPHomeStage.redApple);
      expect(popup.collected, priorCount);
      expect(popup.amount, tile == 2 ? .05 : inInclusiveRange(.1, .2));
      expect(TPHomeProgress.rewardLabel(popup.stage, popup.amount), label);
      expect(popup.requiresAd, isTrue);
      await tester.tap(
        find.descendant(
          of: offer,
          matching: find.text('Continue', findRichText: true),
        ),
      );
      await tester.pump();
      if (!ads.skipAd) {
        await tester.pumpAndSettle();
        expect(shown, tile ~/ 2);
        expect(offer, findsOneWidget);
        expect(earnings, findsNothing);
        expect(preferences.getDouble(local.tp_pig_level_indexName), priorCount);
        await sendRewardedEvent('Hidden');
      }
      await tester.pump();
      expect(offer, findsNothing);
      if (priorCount == TPHomeProgress.redAppleGoal) {
        final animation = tester.widget<TPEarningsAnimation>(earnings);
        expect(animation.appleAsset, TPHomeProgress.appleAsset(popup.stage));
        expect(animation.rewardLabel, label);
        expect(
          find.descendant(
            of: earnings,
            matching: find.text('10 / 10', findRichText: true),
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(milliseconds: 1700));
        await tester.pumpAndSettle();
      }
      expect(earnings, findsNothing);
      expect(_throwButton.hitTestable(), findsOneWidget);
      expect(tester.widget<TPDiceBoard>(board).highlight, tile);
      expect(preferences.getDouble(local.tp_pig_level_indexName), 10);
      expect(local.tp_pig_level_index, 10);
    }
  });

  for (final (stage, level, cap) in [
    (TPHomeStage.redApple, 1, 10.0),
    (TPHomeStage.goldApple, 2, 5.0),
  ]) {
    testWidgets('A capped ${stage.name} wheel still shows its prize popup', (
      tester,
    ) async {
      final local = TPLocalProvider.instance;
      SharedPreferences.setMockInitialValues({
        local.tp_pig_levelName: level,
        local.tp_dolas_numberName: 99.0,
        local.tp_pig_level_indexName: cap,
        TPDiceProgress.storageKey: ['1', '2', '2', '2', '0'],
        TPDiceProgress.wheelIntroSeenKey: true,
      });
      final preferences = await SharedPreferences.getInstance();
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _openDice(tester);

      final board = find.byType(TPDiceBoard);
      final initialBoard = tester.widget<TPDiceBoard>(board);
      expect(initialBoard.wheelSymbols, 2);
      await tester.tap(_throwButton);
      await tester.pump();
      await tester.pump();

      final earnings = find.byType(TPAppleRewardDialog);
      expect(earnings, findsOneWidget);
      final popup = tester.widget<TPAppleRewardDialog>(earnings);
      expect(
        initialBoard.wheelRewardLabels,
        contains(TPHomeProgress.rewardLabel(stage, popup.amount)),
      );
      expect(popup.amount, greaterThan(0));
      expect(popup.stage, stage);
      expect(popup.collected, cap);
      final showAd = stage == TPHomeStage.redApple;
      expect(popup.requiresAd, showAd);
      expect(find.byType(TPEarningsAnimation), findsNothing);
      expect(_throwButton, findsNothing);
      expect(preferences.getDouble(local.tp_pig_level_indexName), cap);
      expect(preferences.getDouble(local.tp_dolas_numberName), 99.0);
      expect(preferences.getStringList(TPDiceProgress.storageKey), [
        '0',
        '5',
        '0',
        '0',
        '0',
      ]);

      await tester.tap(
        find.descendant(
          of: earnings,
          matching: showAd
              ? find.byIcon(Icons.close_rounded)
              : find.text('Continue', findRichText: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(earnings, findsNothing);
      expect(tester.widget<TPDiceBoard>(board).wheelSymbols, 0);
      expect(_throwButton.hitTestable(), findsOneWidget);
      expect(local.tp_pig_level_index, cap);
    });
  }

  testWidgets(
    'The wheel stays visible as the die rolls and the highlight walks',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        TPDiceProgress.storageKey: ['1', '1', '1', '2', '0'],
      });
      await _openDice(tester);
      final boardFinder = find.byType(TPDiceBoard);
      final wheel = find.byKey(const ValueKey('tp-dice-board-wheel'));
      final progress = find.byKey(const ValueKey('tp-dice-wheel-progress'));
      final flight = find.byKey(const ValueKey('tp-dice-flight'));
      final tumble = find.byKey(const ValueKey('tp-dice-tumble'));
      final result = find.byKey(const ValueKey('tp-dice-roll-result'));
      final returning = find.byKey(const ValueKey('tp-dice-return'));
      final counterDie = find.byKey(const ValueKey('tp-dice-counter-die'));
      final visited = <int?>[];
      void recordHighlight() {
        final position = tester.widget<TPDiceBoard>(boardFinder).highlight;
        if (visited.isEmpty || visited.last != position) visited.add(position);
      }

      final wheelRect = tester.getRect(wheel);
      final progressRect = tester.getRect(progress);
      final counterCenter = tester.getCenter(counterDie);
      void expectWheelDuringRoll() {
        expect(tester.getRect(wheel), wheelRect);
        expect(tester.getRect(progress), progressRect);
        expect(find.text('1/3', findRichText: true), findsOneWidget);
      }

      recordHighlight();
      await tester.tap(_throwButton);
      await tester.pump();
      var sawFlight = false;
      var sawTumble = false;
      for (var frame = 0; frame < 60 && result.evaluate().isEmpty; frame++) {
        expectWheelDuringRoll();
        sawFlight |= flight.evaluate().isNotEmpty;
        sawTumble |= tumble.evaluate().isNotEmpty;
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(sawFlight, isTrue);
      expect(sawTumble, isTrue);
      expect(result, findsOneWidget);
      expect(tester.widget<TPDiceArtwork>(result).face, 4);
      expect(find.bySemanticsLabel('Rolled 4'), findsOneWidget);
      for (var frame = 0; frame < 30 && returning.evaluate().isEmpty; frame++) {
        expectWheelDuringRoll();
        expect(result, findsOneWidget);
        recordHighlight();
        await tester.pump(const Duration(milliseconds: 50));
      }
      recordHighlight();
      expect(visited, [1, 2, 3, 4, 5]);
      expect(returning, findsOneWidget);
      final returnDistances = <double>[];
      for (
        var frame = 0;
        frame < 20 && returning.evaluate().isNotEmpty;
        frame++
      ) {
        expect(wheel, findsOneWidget);
        expect(find.text('2/3', findRichText: true), findsOneWidget);
        expect(tester.widget<TPDiceArtwork>(result).face, 4);
        expect(counterDie, findsNothing);
        returnDistances.add(
          (tester.getCenter(returning) - counterCenter).distance,
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(returnDistances.last, lessThan(returnDistances.first));
      await tester.pumpAndSettle();

      expect(result, findsNothing);
      expect(returning, findsNothing);
      expect(tester.getCenter(counterDie), counterCenter);
      expect(tester.widget<TPDiceArtwork>(counterDie).face, 4);
      expect(wheel, findsOneWidget);
      expect(find.text('2/3', findRichText: true), findsOneWidget);
      expect(tester.widget<TPDiceBoard>(boardFinder).highlight, 5);
      expect(tester.widget<TPDiceBoard>(boardFinder).wheelSymbols, 2);
    },
  );

  for (final firstCompletion in [true, false]) {
    testWidgets(
      firstCompletion
          ? 'The first third symbol celebrates before granting its wheel prize'
          : 'A later third symbol grants its wheel prize without celebrating',
      (tester) async {
        const startingCash = 22.86;
        final local = TPLocalProvider.instance;
        SharedPreferences.setMockInitialValues({
          local.tp_dolas_numberName: startingCash,
          TPDiceProgress.storageKey: ['1', '2', '2', '2', '0'],
          if (!firstCompletion) TPDiceProgress.wheelIntroSeenKey: true,
        });
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );

        final messenger = tester.binding.defaultBinaryMessenger;
        const adChannels = [
          MethodChannel('cloudx_flutter_sdk'),
          MethodChannel('thinkup_sdk'),
        ];
        final adCalls = <String>[];
        for (final channel in adChannels) {
          messenger.setMockMethodCallHandler(channel, (call) async {
            adCalls.add(call.method);
            return null;
          });
        }
        addTearDown(() {
          for (final channel in adChannels) {
            messenger.setMockMethodCallHandler(channel, null);
          }
        });

        await _openDice(tester);
        final boardFinder = find.byType(TPDiceBoard);
        final shownOffers = tester
            .widget<TPDiceBoard>(boardFinder)
            .wheelRewardLabels;
        expect(tester.widget<TPDiceBoard>(boardFinder).wheelSymbols, 2);
        await tester.tap(_throwButton);
        await tester.pump();
        await tester.pump();

        final celebration = find.byKey(
          const ValueKey('tp-dice-first-wheel-celebration'),
        );
        final expandedWheel = find.byKey(
          const ValueKey('tp-dice-expanded-wheel'),
        );
        final earnings = find.byType(TPEarningsAnimation);
        final preferences = await SharedPreferences.getInstance();
        if (firstCompletion) {
          expect(celebration, findsOneWidget);
          expect(expandedWheel, findsNothing);
          expect(earnings, findsNothing);
          await tester.pump(const Duration(milliseconds: 1799));
          expect(celebration, findsOneWidget);
          expect(earnings, findsNothing);
          expect(
            preferences.getDouble(local.tp_dolas_numberName),
            startingCash,
          );
          await tester.pump(const Duration(milliseconds: 1));
          await tester.pump();
        }

        expect(celebration, findsNothing);
        expect(preferences.getBool(TPDiceProgress.wheelIntroSeenKey), isTrue);
        expect(expandedWheel, findsOneWidget);
        expect(find.byType(TPDiceFortuneTitle), findsOneWidget);
        expect(_throwButton, findsNothing);
        expect(earnings, findsOneWidget);
        final credited =
            preferences.getDouble(local.tp_dolas_numberName)! - startingCash;
        expect(credited, inInclusiveRange(7.99, 12.01));
        expect(shownOffers, contains(TPPaymentConfig.money(credited)));
        expect(
          tester.widget<TPEarningsAnimation>(earnings).rewardLabel,
          TPPaymentConfig.money(credited),
        );
        expect(preferences.getStringList(TPDiceProgress.storageKey), [
          '0',
          '5',
          '0',
          '0',
          '0',
        ]);
        expect(adCalls, isEmpty);

        await tester.pumpAndSettle();
        expect(earnings, findsNothing);
        expect(find.byType(TPDiceFortuneTitle), findsNothing);
        expect(_throwButton.hitTestable(), findsOneWidget);
        final restored = tester.widget<TPDiceBoard>(boardFinder);
        expect(restored.highlight, 5);
        expect(restored.wheelSymbols, 0);
      },
    );
  }
}

class _RollTwo extends Fake implements Random {
  @override
  int nextInt(int max) => 1;
}
