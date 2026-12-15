import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPDialog/TPAccountDialogs.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPDialog/TPDialogs.dart';
import 'package:treeperks/TPDialog/TPQuizDialogs.dart';
import 'package:treeperks/TPDialog/TPRewardDialogs.dart';
import 'package:treeperks/TPMainVC/TPQuizPage.dart';
import 'package:treeperks/TPTool/TPAdManger.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';

void main() {
  final reward = find.byType(TPQuizDialog);
  final claim = find.byKey(const ValueKey('tp-quiz-dialog-claim'));
  final close = find.byKey(const ValueKey('tp-quiz-reward-close'));
  final badge = find.descendant(of: reward, matching: find.byType(TPAdBadge));

  testWidgets('The guided Quiz reward is claimed directly', (tester) async {
    await _prepareQuizView(tester);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final result = TPDialogs.showQuizAnswerReward(
      tester.element(find.byType(Scaffold)),
      stage: TPHomeStage.cash,
      amount: 8.25,
      requireClaim: true,
    );
    await tester.pumpAndSettle();

    final offer = tester.widget<TPQuizDialog>(reward);
    expect(offer.kind, TPQuizDialogKind.rewards);
    expect(offer.rewardStage, TPHomeStage.cash);
    expect(offer.rewardAmount, 8.25);
    expect(badge, findsNothing);
    expect(close, findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(reward, findsOneWidget);

    await tester.tap(claim);
    await tester.pumpAndSettle();
    expect(reward, findsNothing);
    expect(await result, isTrue);
  });

  testWidgets(
    'Normal Quiz rewards settle only after the rewarded ad closes',
    (tester) async {
      await _prepareQuizView(tester);
      final local = TPLocalProvider.instance;
      SharedPreferences.setMockInitialValues({local.tp_dolas_numberName: 0.0});
      final preferences = await SharedPreferences.getInstance();
      local.restoreDollarBalance(preferences);
      local.restoreTreeLevel(preferences);

      const cloudX = MethodChannel('cloudx_flutter_sdk');
      const connectivity = MethodChannel(
        'dev.fluttercommunity.plus/connectivity',
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      final shown = <String>[];
      messenger.setMockMethodCallHandler(connectivity, (_) async => 'wifi');
      messenger.setMockMethodCallHandler(cloudX, (call) async {
        if (call.method.startsWith('show')) {
          shown.add(call.method);
          return null;
        }
        return switch (call.method) {
          'isInitialized' => false,
          'initialize' => {'success': true},
          'isRewardedReady' || 'isInterstitialReady' => true,
          'loadRewarded' || 'loadInterstitial' => null,
          _ => throw MissingPluginException(call.method),
        };
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(cloudX, null);
        messenger.setMockMethodCallHandler(connectivity, null);
      });

      expect((await CloudX.initialize(appKey: 'test')).success, isTrue);
      final ads = TPPigAds();
      ads.preloadForLaunch('cloudx', interstitial: false);
      ads.preloadForLaunch('cloudx', interstitial: true);

      Future<void> sendAdEvent(String event, {required bool rewarded}) async {
        final config = ads.psPigAdModel!;
        final id = (rewarded ? config.rv : config.iv)
            .firstWhere((ad) => ad.platform == 'cloudx')
            .unitId;
        await messenger.handlePlatformMessage(
          cloudX.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(
              'On${rewarded ? 'Rewarded' : 'Interstitial'}${event}Event',
              {
                'adUnitId': id,
                'ad': {
                  'adUnitId': id,
                  'adFormat': rewarded ? 'rewarded' : 'interstitial',
                  'networkName': 'mock',
                  'revenue': 0.01,
                },
              },
            ),
          ),
          (_) {},
        );
        await tester.pump();
      }

      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      await sendAdEvent('Loaded', rewarded: false);
      final missed = TPDialogs.showQuizAnswerReward(
        tester.element(find.byType(Scaffold)),
        stage: TPHomeStage.cash,
        amount: 8.25,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TPQuizDialog>(reward).rewardStage, TPHomeStage.cash);
      expect(badge, findsOneWidget);
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(reward, findsNothing);
      expect(await missed, isFalse);
      expect(shown, isEmpty);
      expect(find.byType(TPAccountDialog), findsNothing);

      await preferences.setDouble(local.tp_dolas_numberName, 99.75);
      await preferences.setDouble(local.tp_pig_level_indexName, 2);
      await preferences.setInt(local.tp_pig_levelName, 1);
      local.restoreDollarBalance(preferences);
      local.restoreTreeLevel(preferences);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TPQuizPage())),
      );
      await tester.pumpAndSettle();

      final answer = find.byKey(const ValueKey('tp-quiz-answer-a'));
      final payout = find.byType(TPEarningsAnimation);
      Future<void> openAnswerReward(TPHomeStage stage) async {
        await tester.tap(answer);
        await tester.pumpAndSettle();
        final offer = tester.widget<TPQuizDialog>(reward);
        expect(offer.kind, TPQuizDialogKind.rewards);
        expect(offer.rewardStage, stage);
        expect(offer.rewardAmount, greaterThan(0));
        expect(badge, findsOneWidget);
        expect(close, findsOneWidget);
      }

      await openAnswerReward(TPHomeStage.redApple);
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(shown, ['showInterstitial']);
      expect(reward, findsOneWidget);
      expect(payout, findsNothing);
      await sendAdEvent('Hidden', rewarded: false);
      await tester.pumpAndSettle();
      expect(reward, findsNothing);
      expect(payout, findsNothing);
      expect(preferences.getDouble(local.tp_pig_level_indexName), 2);

      await openAnswerReward(TPHomeStage.redApple);
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(shown, ['showInterstitial']);
      expect(reward, findsNothing);
      expect(payout, findsNothing);
      expect(find.byType(TPAccountDialog), findsNothing);
      expect(preferences.getDouble(local.tp_pig_level_indexName), 2);

      await preferences.setInt(local.tp_pig_levelName, 2);
      local.restoreTreeLevel(preferences);
      await tester.pump();
      await sendAdEvent('Loaded', rewarded: true);
      await openAnswerReward(TPHomeStage.goldApple);
      final amount = tester.widget<TPQuizDialog>(reward).rewardAmount;
      await tester.tap(claim);
      await tester.pumpAndSettle();
      expect(shown, ['showInterstitial', 'showRewarded']);
      expect(reward, findsOneWidget);
      await sendAdEvent('ReceivedReward', rewarded: true);
      expect(reward, findsOneWidget);
      expect(payout, findsNothing);
      expect(preferences.getDouble(local.tp_pig_level_indexName), 2);
      await sendAdEvent('Hidden', rewarded: true);
      await tester.pump();
      expect(reward, findsNothing);
      expect(payout, findsOneWidget);
      expect(
        preferences.getDouble(local.tp_pig_level_indexName),
        closeTo(2 + amount, .001),
      );
      await tester.pumpAndSettle();
      expect(payout, findsNothing);
      expect(preferences.getDouble(local.tp_dolas_numberName), 99.75);
    },
    skip: TPPigAds().skipAd,
  );
}

Future<void> _prepareQuizView(WidgetTester tester) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.binding.setSurfaceSize(const Size(375, 812));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}
