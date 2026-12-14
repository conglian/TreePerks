import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPDialog/TPEventDialogs.dart';
import 'package:treeperks/TPDialog/TPRewardDialogs.dart';
import 'package:treeperks/TPGuide/TPOnboardingFlow.dart';
import 'package:treeperks/TPGuide/TPOnboardingManager.dart';
import 'package:treeperks/TPMainVC/TPHomePage.dart';
import 'package:treeperks/TPMainVC/TPHomeTree.dart';
import 'package:treeperks/TPTool/TPDailyCheckIn.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';
import 'package:treeperks/TPTool/TPImg.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';
import 'package:treeperks/TPTool/TPPaymentConfig.dart';
import 'package:treeperks/TPTool/TPRankData.dart';
import 'package:treeperks/TPTool/TPText.dart';

void main() {
  testWidgets('Home tree follows the persisted level and live level changes', (
    tester,
  ) async {
    final local = TPLocalProvider.instance;
    SharedPreferences.setMockInitialValues({local.tp_pig_levelName: 0});
    local.restoreTreeLevel(await SharedPreferences.getInstance());
    await tester.pumpWidget(const MaterialApp(home: TPHomeTree()));

    String poster() => tester.widget<TPImg>(find.byType(TPImg)).name;
    expect(poster(), 'assets/image/home/tp_home_tree.png');
    final sway = find.descendant(
      of: find.byType(TPHomeTree),
      matching: find.byType(Transform),
    );
    final initial = tester.widget<Transform>(sway).transform;
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.widget<Transform>(sway).transform, isNot(initial));

    await local.updateint(local.tp_pig_levelName, 1);
    await tester.pump();
    expect(
      poster(),
      'assets/image/dialog/account/tp_dialog_account_apple_tree.png',
    );

    await local.updateint(local.tp_pig_levelName, 2);
    await tester.pump();
    expect(poster(), 'assets/image/home/tp_home_gold_tree.png');
  });

  testWidgets('The three home tree Spine clips are bundled', (tester) async {
    const path = 'assets/spine/app tree';
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final bundled = manifest.listAssets();
    for (final file in [
      'skeleton.atlas.txt',
      'skeleton.png',
      'home-trees.json',
      'gold-apple.png',
    ]) {
      expect(bundled, contains('$path/$file'));
    }
    final skeleton =
        jsonDecode(await rootBundle.loadString('$path/home-trees.json'))
            as Map<String, dynamic>;
    final animations = skeleton['animations'] as Map<String, dynamic>;
    expect(animations.keys, unorderedEquals(['cash', 'redApple', 'goldApple']));
  });

  testWidgets(
    'The home header follows cash, red apple, pending and gold stages',
    (tester) async {
      final local = TPLocalProvider.instance;
      SharedPreferences.setMockInitialValues({
        local.tp_dolas_numberName: 98.50,
      });
      final preferences = await SharedPreferences.getInstance();
      local.restoreDollarBalance(preferences);
      local.restoreTreeLevel(preferences);
      var openCashCount = 0;
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TPHomePage(onCash: () => openCashCount++)),
        ),
      );
      await tester.pump();
      expect(
        find.text(r'Current earnings $98.50 / $100', findRichText: true),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('tp-home-earnings')));
      expect(openCashCount, 1);

      expect(await TPHomeProgress.grant(TPHomeStage.cash, 2), .50);
      expect(local.tp_dolas_number, 99.0);
      expect(await TPHomeProgress.grant(TPHomeStage.redApple, 3), 3);
      await tester.pump();
      expect(find.text('Red Apple Tree'), findsOneWidget);
      expect(find.text('3 / 10'), findsOneWidget);

      await preferences.setBool(local.tp_tx_ing_statusName, true);
      local.restoreTreeLevel(preferences);
      await tester.pump();
      expect(find.text('In Progress'), findsOneWidget);

      await preferences.setBool(local.tp_tx_ing_statusName, false);
      await preferences.setInt(local.tp_pig_levelName, 2);
      await preferences.setDouble(local.tp_pig_level_indexName, 4.9);
      local.restoreTreeLevel(preferences);
      expect(await TPHomeProgress.grant(TPHomeStage.goldApple, 1), .1);
      await tester.pump();
      expect(find.text('Golden Apple Tree'), findsOneWidget);
      expect(find.text('5 / 5'), findsOneWidget);
    },
  );

  test('Daily check-in rolls Day 7 over and ignores missed days', () async {
    SharedPreferences.setMockInitialValues({
      'tp_daily_check_in': ['2026-12-09', '6'],
    });
    final preferences = await SharedPreferences.getInstance();
    final seventhDay = DateTime(2026, 12, 10);
    expect(TPDailyCheckIn.read(preferences, seventhDay).day, 7);
    expect(await TPDailyCheckIn.claim(preferences, seventhDay), isTrue);
    expect(await TPDailyCheckIn.claim(preferences, seventhDay), isFalse);
    expect(TPDailyCheckIn.read(preferences, DateTime(2026, 12, 11)).day, 1);
    expect(
      await TPDailyCheckIn.claim(preferences, DateTime(2026, 12, 11)),
      isTrue,
    );
    expect(
      TPDailyCheckIn.read(preferences, DateTime(2026, 12, 13)).completedDays,
      0,
    );
  });

  testWidgets('Home can check in on Day 1 during the final onboarding step', (
    tester,
  ) async {
    final local = TPLocalProvider.instance;
    const balance = 87.57;
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: TPOnboardingManager.lastStep,
      local.tp_dolas_numberName: balance,
      local.tp_pig_levelName: 0,
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      const MaterialApp(home: TPOnboardingFlow(repeatAfterCompletion: false)),
    );
    await tester.pump();
    final treeTab = find.byKey(const ValueKey('tp-tab-tree'));
    await tester.tap(treeTab);
    await tester.pump();
    await tester.pump();

    final calendar = find.byKey(const ValueKey('tp-home-bubble-3'));
    final badge = find.descendant(
      of: calendar,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is TPImg &&
            widget.name == 'assets/image/home/tp_home_calendar_badge.png',
      ),
    );
    final dayOne = find.descendant(
      of: calendar,
      matching: find.text('Day 01', findRichText: true),
    );
    expect(dayOne, findsOneWidget);
    expect(badge, findsOneWidget);

    await tester.tap(calendar);
    await tester.pump();
    final claim = find.text('Claim', findRichText: true);
    expect(claim.hitTestable(), findsOneWidget);
    await tester.tap(claim);
    await tester.pump();
    await tester.pump();

    final checkIn = TPDailyCheckIn.read(preferences, DateTime.now());
    expect(checkIn.completedDays, 1);
    expect(checkIn.claimedToday, isTrue);
    expect(dayOne, findsOneWidget);
    expect(badge, findsNothing);
    expect(claim, findsNothing);
    expect(preferences.getDouble(local.tp_dolas_numberName), balance);
    expect(find.byType(TPEarningsAnimation), findsNothing);
    expect(
      preferences.getInt(TPOnboardingManager.progressKey),
      TPOnboardingManager.lastStep,
    );
  });

  for (final (day, level, balance, startingApples, appleCount) in [
    (6, 0, 24.0, 0.0, 0.0),
    (7, 0, 24.0, 0.0, 0.0),
    (7, 1, 99.0, 0.0, 3.0),
    (7, 2, 99.0, 0.0, 1.0),
    (7, 1, 99.0, 10.0, 10.0),
    (7, 2, 99.0, 5.0, 5.0),
  ]) {
    testWidgets(
      'Home check-in day $day on tree level $level with $startingApples apples uses the configured reward',
      (tester) async {
        final local = TPLocalProvider.instance;
        final today = DateTime.now();
        final yesterday = DateTime(today.year, today.month, today.day - 1);
        SharedPreferences.setMockInitialValues({
          TPDailyCheckIn.recordKey: [
            TPUserDataManager.dayKey(yesterday),
            '${day - 1}',
          ],
          local.tp_dolas_numberName: balance,
          local.tp_pig_levelName: level,
          local.tp_pig_level_indexName: startingApples,
        });
        final preferences = await SharedPreferences.getInstance();
        await tester.binding.setSurfaceSize(const Size(375, 812));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: TPHomePage(autoCheckIn: true)),
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));

        final claim = find.text('Claim', findRichText: true);
        expect(claim.hitTestable(), findsOneWidget);
        await tester.tap(claim);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        final checkIn = TPDailyCheckIn.read(preferences, today);
        expect(checkIn.completedDays, day);
        expect(checkIn.claimedToday, isTrue);
        expect(
          preferences.getDouble(local.tp_pig_level_indexName) ?? 0,
          appleCount,
        );
        final cash = preferences.getDouble(local.tp_dolas_numberName)!;
        final earnings = find.byType(TPEarningsAnimation);
        final appleReward = find.byType(TPAppleRewardDialog);
        if (day < 7) {
          expect(cash, balance);
          expect(earnings, findsNothing);
          expect(appleReward, findsNothing);
        } else if (level == 0) {
          expect(cash - balance, inInclusiveRange(8, 12));
          expect(
            tester.widget<TPEarningsAnimation>(earnings).rewardLabel,
            TPPaymentConfig.money(cash - balance),
          );
          expect(appleReward, findsNothing);
        } else {
          expect(cash, balance);
          expect(earnings, findsNothing);
          final popup = tester.widget<TPAppleRewardDialog>(appleReward);
          expect(
            popup.stage,
            level == 1 ? TPHomeStage.redApple : TPHomeStage.goldApple,
          );
          expect(popup.collected, appleCount);
          expect(
            popup.requiresAd,
            level == 1 && appleCount == TPHomeProgress.redAppleGoal,
          );
          if (startingApples == appleCount) {
            final range = level == 1
                ? inInclusiveRange(.10, .20)
                : inInclusiveRange(.05, .10);
            expect(popup.amount, range);
            expect(await TPDailyCheckIn.claim(preferences, today), isFalse);
          } else {
            expect(popup.amount, appleCount - startingApples);
          }
        }
      },
    );
  }

  testWidgets('The first timed bubble starts when the guide ends', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final key = TPHomeProgress.timedBubbleReadyKey;
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TPHomePage(isOnboarding: true))),
    );
    await tester.pump();
    expect(preferences.getInt(key), isNull);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TPHomePage())),
    );
    await tester.pump();
    final deadline = preferences.getInt(key)!;
    expect(
      DateTime.fromMillisecondsSinceEpoch(
        deadline,
      ).difference(DateTime.now()).inSeconds,
      inInclusiveRange(1797, 1800),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TPHomePage())),
    );
    await tester.pump();
    expect(preferences.getInt(key), deadline);
  });

  testWidgets('An oversized saved bubble deadline is capped at 30 minutes', (
    tester,
  ) async {
    final oldDeadline = DateTime.now().add(const Duration(hours: 3));
    final key = TPHomeProgress.timedBubbleReadyKey;
    SharedPreferences.setMockInitialValues({
      key: oldDeadline.millisecondsSinceEpoch,
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TPHomePage())),
    );
    await tester.pump();
    expect(
      DateTime.fromMillisecondsSinceEpoch(
        preferences.getInt(key)!,
      ).difference(DateTime.now()).inSeconds,
      inInclusiveRange(1797, 1800),
    );
  });

  for (final (stage, level, cap, minimum, maximum) in [
    (TPHomeStage.redApple, 1, 10.0, 0.10, 0.20),
    (TPHomeStage.goldApple, 2, 5.0, 0.05, 0.10),
  ]) {
    testWidgets(
      'Capped ${stage.name} bubbles keep offers and restart the timer',
      (tester) async {
        final local = TPLocalProvider.instance;
        final readyAt = DateTime.now().subtract(const Duration(seconds: 1));
        final deadline = TPHomeProgress.timedBubbleReadyKey;
        SharedPreferences.setMockInitialValues({
          local.tp_pig_levelName: level,
          local.tp_pig_level_indexName: cap,
          local.tp_dolas_numberName: 99.0,
          deadline: readyAt.millisecondsSinceEpoch,
        });
        final preferences = await SharedPreferences.getInstance();
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await tester.binding.setSurfaceSize(const Size(375, 812));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: TPHomePage())),
        );
        await tester.pumpAndSettle();

        Finder bubble(int order) =>
            find.byKey(ValueKey('tp-home-bubble-$order'));
        Finder tapTarget(int order) =>
            find.descendant(of: bubble(order), matching: find.byType(InkWell));
        String rewardLabel(int order) => tester
            .widget<TPText>(
              find.descendant(
                of: bubble(order),
                matching: find.byWidgetPredicate(
                  (widget) => widget is TPText && widget.text.startsWith('+'),
                ),
              ),
            )
            .text;
        void expectRewardOffers() {
          for (final order in [2, 4, 5]) {
            expect(
              double.tryParse(rewardLabel(order)),
              inInclusiveRange(minimum, maximum),
            );
            expect(
              find.descendant(
                of: bubble(order),
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is TPImg &&
                      widget.name == TPHomeProgress.appleAsset(stage),
                ),
              ),
              findsOneWidget,
            );
          }
        }

        expectRewardOffers();
        for (final order in [2, 4, 5]) {
          expect(tapTarget(order), findsOneWidget);
        }
        final displayedReward = rewardLabel(4);
        await tester.tap(tapTarget(4));
        await tester.pump();
        await tester.pump();
        final reward = find.byType(TPAppleRewardDialog);
        expect(reward, findsOneWidget);
        expect(find.byType(TPEarningsAnimation), findsNothing);
        final popup = tester.widget<TPAppleRewardDialog>(reward);
        expect(popup.amount, double.parse(displayedReward));
        expect(popup.stage, stage);
        expect(popup.collected, cap);
        final atRedCap = stage == TPHomeStage.redApple;
        expect(popup.requiresAd, atRedCap);
        expect(preferences.getDouble(local.tp_pig_level_indexName), cap);
        await tester.tap(
          find.descendant(
            of: reward,
            matching: atRedCap
                ? find.byType(TPDialogCloseButton)
                : find.text('Continue', findRichText: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(reward, findsNothing);

        expect(preferences.getDouble(local.tp_pig_level_indexName), cap);
        expect(local.tp_pig_level_index, cap);
        expect(preferences.getDouble(local.tp_dolas_numberName), 99.0);
        final next = DateTime.fromMillisecondsSinceEpoch(
          preferences.getInt(deadline)!,
        );
        expect(
          next.difference(DateTime.now()).inSeconds,
          inInclusiveRange(1797, 1800),
        );
        expect(tapTarget(4), findsNothing);
        expect(
          find.descendant(
            of: bubble(4),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is TPText &&
                  RegExp(r'^\d{2}:\d{2}:\d{2}$').hasMatch(widget.text),
            ),
          ),
          findsOneWidget,
        );
        for (final order in [2, 5]) {
          expect(tapTarget(order), findsOneWidget);
        }
        expectRewardOffers();
      },
    );
  }

  for (final (stage, level, initialBalance, startingApples, payment) in [
    (TPHomeStage.cash, 0, 22.86, 0.0, null),
    (TPHomeStage.cash, 0, 98.50, 0.0, 1),
    (TPHomeStage.redApple, 1, 99.0, 0.0, 1),
    (TPHomeStage.goldApple, 2, 99.0, 0.0, null),
    (TPHomeStage.redApple, 1, 99.0, 9.50, null),
  ]) {
    testWidgets(
      'Timed ${stage.name} reward at $initialBalance and $startingApples apples opens the correct receipt',
      (tester) async {
        final local = TPLocalProvider.instance;
        final previousDeadline = DateTime.now().subtract(
          const Duration(seconds: 1),
        );
        SharedPreferences.setMockInitialValues({
          local.tp_pig_levelName: level,
          local.tp_dolas_numberName: initialBalance,
          local.tp_pig_level_indexName: startingApples,
          local.tp_account_seled_indexName: ?payment,
          TPHomeProgress.timedBubbleReadyKey:
              previousDeadline.millisecondsSinceEpoch,
        });
        final preferences = await SharedPreferences.getInstance();
        await tester.binding.setSurfaceSize(const Size(430, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: EdgeInsets.only(top: 57),
                child: TPHomePage(),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));

        final bubble = find.byKey(const ValueKey('tp-home-bubble-4'));
        final homeCard = find.byKey(const ValueKey('tp-home-earnings'));
        final homeBounds = tester.getRect(homeCard);
        final animation = find.byType(TPEarningsAnimation);
        final appleReward = find.byType(TPAppleRewardDialog);
        Finder earnings(double amount) => find.descendant(
          of: animation,
          matching: find.text(
            'Current earnings ${TPPaymentConfig.money(amount)} / \$100',
            findRichText: true,
          ),
        );
        expect(
          find.descendant(of: bubble, matching: find.text('AD')),
          findsNothing,
        );
        final amountLabel = find.descendant(
          of: bubble,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is TPText &&
                (widget.text.startsWith(r'$') || widget.text.startsWith('+')),
          ),
        );
        final displayedReward = tester.widget<TPText>(amountLabel).text;
        await tester.tap(bubble);
        await tester.pump();
        await tester.pump();

        if (stage.isApple) {
          expect(appleReward, findsOneWidget);
          expect(animation, findsNothing);
        } else {
          expect(appleReward, findsNothing);
          expect(animation, findsOneWidget);
          final overlayBounds = tester.getRect(
            find.descendant(of: animation, matching: homeCard),
          );
          expect(
            (overlayBounds.topLeft - homeBounds.topLeft).distance,
            lessThan(.05),
          );
          expect(
            (overlayBounds.bottomRight - homeBounds.bottomRight).distance,
            lessThan(.05),
          );
          expect(earnings(initialBalance), findsOneWidget);
        }
        await tester.pump(const Duration(milliseconds: 700));

        final savedBalance = preferences.getDouble(local.tp_dolas_numberName)!;
        if (initialBalance == 98.50) {
          expect(savedBalance, 99.0);
        } else if (stage == TPHomeStage.cash) {
          expect(
            savedBalance,
            inInclusiveRange(initialBalance + 8, initialBalance + 12),
          );
        } else {
          expect(savedBalance, initialBalance);
        }
        final savedApples =
            preferences.getDouble(local.tp_pig_level_indexName) ?? 0;
        final nextDeadline = DateTime.fromMillisecondsSinceEpoch(
          preferences.getInt(TPHomeProgress.timedBubbleReadyKey)!,
        );
        expect(
          nextDeadline.difference(DateTime.now()).inSeconds,
          inInclusiveRange(1797, 1800),
        );

        expect(find.text('Bonus Chest!'), findsNothing);
        if (stage.isApple) {
          final offeredAmount = double.parse(displayedReward);
          final popup = tester.widget<TPAppleRewardDialog>(appleReward);
          expect(popup.stage, stage);
          expect(popup.amount, offeredAmount);
          expect(savedApples, closeTo(startingApples + offeredAmount, .0001));
          expect(popup.collected, savedApples);
          await tester.tap(find.text('Continue', findRichText: true));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(appleReward, findsNothing);
        } else {
          final amount = savedBalance - initialBalance;
          expect(savedApples, 0);
          expect(TPHomeProgress.rewardLabel(stage, amount), displayedReward);
          expect(
            find.descendant(
              of: animation,
              matching: find.text(
                TPHomeProgress.rewardLabel(stage, amount),
                findRichText: true,
              ),
            ),
            findsOneWidget,
          );
          final platform = payment == 1 ? 'cashapp' : 'paypal';
          expect(
            find.descendant(
              of: animation,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is TPImg &&
                    widget.name ==
                        'assets/image/cash/tp_cash_${platform}_selected.png',
              ),
            ),
            findsOneWidget,
          );
          final sprite = find.descendant(
            of: find.byKey(const ValueKey('tp-dialog-reward-flight-0')),
            matching: find.byType(TPImg),
          );
          expect(
            tester.widget<TPImg>(sprite).name,
            'assets/image/onboarding/06_10/tp_onboarding_07_cash_bill.png',
          );
          expect(earnings(initialBalance), findsNothing);
          expect(earnings(savedBalance), findsNothing);

          final flightHeight = tester.getCenter(sprite).dy;
          await tester.pump(const Duration(milliseconds: 120));
          expect(tester.getCenter(sprite).dy, lessThan(flightHeight));
          await tester.pump(const Duration(milliseconds: 650));
          expect(earnings(savedBalance), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 200));
          await tester.pump(const Duration(milliseconds: 200));
          expect(animation, findsNothing);
        }
        final restartedDeadline = preferences.getInt(
          TPHomeProgress.timedBubbleReadyKey,
        )!;
        expect(
          restartedDeadline,
          greaterThanOrEqualTo(nextDeadline.millisecondsSinceEpoch),
        );
        expect(
          DateTime.fromMillisecondsSinceEpoch(
            restartedDeadline,
          ).difference(DateTime.now()).inSeconds,
          inInclusiveRange(1797, 1800),
        );
        expect(amountLabel, findsOneWidget);
        final countdown = tester.widget<TPText>(
          find.descendant(
            of: bubble,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is TPText &&
                  RegExp(r'^\d{2}:\d{2}:\d{2}$').hasMatch(widget.text),
            ),
          ),
        );
        final [hours, minutes, seconds] = countdown.text
            .split(':')
            .map(int.parse)
            .toList();
        expect(
          hours * 3600 + minutes * 60 + seconds,
          inInclusiveRange(1797, 1800),
        );
      },
    );
  }
}
