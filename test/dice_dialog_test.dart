import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPDialog/TPAccountDialogs.dart';
import 'package:treeperks/TPDialog/TPDiceDialogs.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPDialog/TPDialogs.dart';
import 'package:treeperks/TPDialog/TPEventDialogs.dart';
import 'package:treeperks/TPDialog/TPRewardDialogs.dart';
import 'package:treeperks/TPTool/TPAdManger.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';

void main() {
  testWidgets('Dice and apple rewards use the selected ad action', (
    tester,
  ) async {
    final local = TPLocalProvider.instance;
    SharedPreferences.setMockInitialValues({local.tp_dolas_numberName: 0.0});
    final preferences = await SharedPreferences.getInstance();
    local.restoreDollarBalance(preferences);
    addTearDown(() async {
      await preferences.setDouble(local.tp_dolas_numberName, 0);
      await preferences.remove(local.tp_pig_levelName);
      await preferences.remove(local.tp_pig_level_indexName);
      local.restoreDollarBalance(preferences);
      local.restoreTreeLevel(preferences);
    });

    final messenger = tester.binding.defaultBinaryMessenger;
    const cloudX = MethodChannel('cloudx_flutter_sdk');
    const connectivity = MethodChannel(
      'dev.fluttercommunity.plus/connectivity',
    );
    messenger.setMockMethodCallHandler(connectivity, (_) async => 'wifi');
    addTearDown(() => messenger.setMockMethodCallHandler(connectivity, null));
    final shown = <String>[];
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

    expect((await CloudX.initialize(appKey: 'test')).success, isTrue);
    final ads = TPPigAds();
    ads.preloadForLaunch('cloudx', interstitial: false);
    ads.preloadForLaunch('cloudx', interstitial: true);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final context = tester.element(find.byType(Scaffold));

    Future<void> sendEvent(String event, {required bool rewarded}) async {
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

    final cashReward = find.byType(TPDiceTileReward);
    final appleReward = find.byType(TPAppleRewardDialog);
    final earnings = find.byType(TPEarningsAnimation);
    final close = find.byIcon(Icons.close_rounded);
    final claimApple = find.descendant(
      of: appleReward,
      matching: find.text('Continue', findRichText: true),
    );
    void expectAppleOffer(TPHomeStage stage, double amount) {
      expect(cashReward, findsNothing);
      final dialog = tester.widget<TPAppleRewardDialog>(appleReward);
      expect(dialog.stage, stage);
      expect(dialog.amount, amount);
      expect(dialog.requiresAd, isTrue);
    }

    await sendEvent('Loaded', rewarded: false);

    final missed = TPDialogs.showDiceTileReward(
      context,
      stage: TPHomeStage.cash,
      prize: 8.13,
    );
    await tester.pumpAndSettle();
    expect(cashReward, findsOneWidget);
    expect(find.text(r'$8.13', findRichText: true), findsWidgets);
    expect(
      find.text(r'Only $100.00 to Cash Out!', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(await missed, isFalse);
    expect(shown, isEmpty);

    await preferences.setDouble(local.tp_dolas_numberName, 99.75);
    local.restoreDollarBalance(preferences);
    final dismissed = TPDialogs.showDiceTileReward(
      context,
      stage: TPHomeStage.redApple,
      prize: 2.35,
    );
    await tester.pumpAndSettle();
    expectAppleOffer(TPHomeStage.redApple, 2.35);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(shown, ['showInterstitial']);
    expect(appleReward, findsOneWidget);
    await sendEvent('Hidden', rewarded: false);
    await tester.pumpAndSettle();
    expect(await dismissed, isFalse);
    expect(appleReward, findsNothing);

    await sendEvent('Loaded', rewarded: true);
    final approved = TPDialogs.showDiceTileReward(
      context,
      stage: TPHomeStage.goldApple,
      prize: .25,
    );
    await tester.pumpAndSettle();
    expectAppleOffer(TPHomeStage.goldApple, .25);
    await tester.tap(claimApple);
    await tester.pumpAndSettle();
    expect(shown, ['showInterstitial', 'showRewarded']);
    expect(appleReward, findsOneWidget);
    await sendEvent('Hidden', rewarded: true);
    await tester.pumpAndSettle();
    expect(await approved, isTrue);
    expect(appleReward, findsNothing);

    final retried = TPDialogs.showDiceTileReward(
      context,
      stage: TPHomeStage.goldApple,
      prize: .25,
    );
    await tester.pumpAndSettle();
    await tester.tap(claimApple);
    await tester.pumpAndSettle();
    expect(appleReward, findsNothing);
    expect(
      find.text('Quick Break—Back Soon !', findRichText: true),
      findsOneWidget,
    );

    await sendEvent('Loaded', rewarded: true);
    await tester.tap(find.text('Try Again', findRichText: true));
    await tester.pumpAndSettle();
    expect(shown, ['showInterstitial', 'showRewarded', 'showRewarded']);
    await sendEvent('Hidden', rewarded: true);
    await tester.pumpAndSettle();
    expect(await retried, isTrue);

    Future<void> dismissAppleReceipt(
      TPHomeStage stage,
      Finder button, {
      bool requiresAd = false,
      String? displayedAd,
    }) async {
      final adCount = shown.length;
      final appleCount = local.tp_pig_level_index;
      final dollarBalance = local.tp_dolas_number;
      final receipt = TPDialogs.showAppleReward(
        context,
        stage: stage,
        amount: .25,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TPAppleRewardDialog>(appleReward).requiresAd,
        requiresAd,
      );
      expect(
        find.descendant(of: appleReward, matching: find.byType(TPAdBadge)),
        requiresAd ? findsOneWidget : findsNothing,
      );
      expect(button, findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(earnings, findsNothing);

      if (displayedAd != null) {
        expect(shown.skip(adCount), [displayedAd]);
        expect(appleReward, findsOneWidget);
        final rewarded = displayedAd == 'showRewarded';
        if (rewarded) {
          await sendEvent('ReceivedReward', rewarded: true);
          expect(appleReward, findsOneWidget);
          expect(earnings, findsNothing);
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
        }
        await sendEvent('Hidden', rewarded: rewarded);
        if (rewarded) {
          await tester.pump(const Duration(milliseconds: 350));
          final animation = tester.widget<TPEarningsAnimation>(earnings);
          expect(animation.appleAsset, TPHomeProgress.appleAsset(stage));
          expect(animation.rewardLabel, '+0.25');
          expect(
            find.descendant(
              of: earnings,
              matching: find.text('10 / 10', findRichText: true),
            ),
            findsOneWidget,
          );
          expect(appleReward, findsNothing);
          final apple = find.byKey(const ValueKey('tp-dialog-reward-flight-0'));
          final y = tester.getCenter(apple).dy;
          await tester.pump(const Duration(milliseconds: 350));
          expect(tester.getCenter(apple).dy, lessThan(y));
          expect(local.tp_pig_level_index, appleCount);
          await tester.pump(const Duration(milliseconds: 1700));
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
        } else {
          expect(earnings, findsNothing);
        }
        await tester.pumpAndSettle();
      } else {
        expect(shown.skip(adCount), isEmpty);
      }
      expect(appleReward, findsNothing);
      expect(earnings, findsNothing);
      expect(find.byType(TPAccountDialog), findsNothing);
      await receipt;
      expect(shown.skip(adCount), [?displayedAd]);
      expect(local.tp_pig_level_index, appleCount);
      expect(local.tp_dolas_number, dollarBalance);
    }

    await sendEvent('Loaded', rewarded: false);
    await dismissAppleReceipt(TPHomeStage.redApple, claimApple);

    await preferences.setDouble(local.tp_dolas_numberName, 0);
    local.restoreDollarBalance(preferences);
    await dismissAppleReceipt(TPHomeStage.redApple, close);

    await preferences.setDouble(local.tp_dolas_numberName, 99.75);
    local.restoreDollarBalance(preferences);
    await dismissAppleReceipt(
      TPHomeStage.redApple,
      close,
      displayedAd: 'showInterstitial',
    );
    await sendEvent('Loaded', rewarded: false);
    await dismissAppleReceipt(
      TPHomeStage.goldApple,
      close,
      displayedAd: 'showInterstitial',
    );
    await dismissAppleReceipt(TPHomeStage.goldApple, close);

    await preferences.setInt(local.tp_pig_levelName, 1);
    await preferences.setDouble(local.tp_pig_level_indexName, 10);
    local.restoreTreeLevel(preferences);
    await sendEvent('Loaded', rewarded: true);
    await dismissAppleReceipt(
      TPHomeStage.redApple,
      claimApple,
      requiresAd: true,
      displayedAd: 'showRewarded',
    );
    await sendEvent('Loaded', rewarded: false);
    await dismissAppleReceipt(
      TPHomeStage.redApple,
      close,
      requiresAd: true,
      displayedAd: 'showInterstitial',
    );
    expect(preferences.getDouble(local.tp_pig_level_indexName), 10);
  });
}
