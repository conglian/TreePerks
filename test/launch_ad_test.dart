import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPBase/TPLaunchController.dart';
import 'package:treeperks/TPBase/TPLaunchPage.dart';
import 'package:treeperks/TPDialog/TPAccountDialogs.dart';
import 'package:treeperks/TPGuide/TPOnboardingManager.dart';
import 'package:treeperks/TPMainVC/TPHomePage.dart';
import 'package:treeperks/TPTool/TPGameProgress.dart';
import 'package:treeperks/main.dart';

void main() {
  testWidgets(
    'Cold-start interstitial and onboarding reward settle on SDK close',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const cloudX = MethodChannel('cloudx_flutter_sdk');
      const topOn = MethodChannel('com.treeperks.growthrecord/topon');
      const thinkUp = MethodChannel('thinkup_sdk');
      final messenger = tester.binding.defaultBinaryMessenger;
      final placements = <String>[];
      String? loadedUnit;
      String? topOnUnit;
      String? playedTopOnUnit;
      String? topOnRewardUnit;
      final playedRewards = <String>[];
      var isReady = false;
      final topOnPrices = Completer<String>();
      final topOnShowResult = Completer<String>();
      final topOnRewardShowResult = Completer<String>();
      messenger.setMockMethodCallHandler(cloudX, (call) async {
        switch (call.method) {
          case 'isInitialized':
            return false;
          case 'initialize':
            return {'success': true};
          case 'loadInterstitial':
            loadedUnit = call.arguments['adUnitId'] as String;
            return null;
          case 'loadRewarded':
            return null;
          case 'isInterstitialReady':
            return isReady;
          case 'showInterstitial':
            placements.add(call.arguments['placement'] as String);
            isReady = false;
            return null;
          default:
            throw MissingPluginException(call.method);
        }
      });
      messenger.setMockMethodCallHandler(topOn, (_) async => null);
      messenger.setMockMethodCallHandler(thinkUp, (call) async {
        switch (call.method) {
          case 'loadInterstitialAd':
            topOnUnit = call.arguments['placementID'] as String;
            return '';
          case 'loadRewardedVideo':
            topOnRewardUnit = call.arguments['placementID'] as String;
            return '';
          case 'getRewardedVideoValidAds':
            return '[]';
          case 'rewardedVideoReady':
            return true;
          case 'showRewardedVideo':
            playedRewards.add(call.arguments['placementID'] as String);
            return topOnRewardShowResult.future;
          case 'getInterstitialValidAds':
            return topOnPrices.future;
          case 'hasInterstitialAdReady':
            return true;
          case 'showInterstitialAd':
            playedTopOnUnit = call.arguments['placementID'] as String;
            return topOnShowResult.future;
          default:
            throw MissingPluginException(call.method);
        }
      });

      Future<void> openApp(int onboardingStep) async {
        await tester.pumpWidget(const SizedBox.shrink());
        SharedPreferences.setMockInitialValues({
          'tp_dolas_number': 0.0,
          TPOnboardingManager.progressKey: onboardingStep,
        });
        await tester.pumpWidget(const TPApp());
        await tester.pump();
      }

      Future<void> sendTopOnEvent(
        String callback, {
        bool rewarded = false,
      }) async {
        await messenger.handlePlatformMessage(
          thinkUp.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(rewarded ? 'RewardedVideoCall' : 'InterstitialCall', {
              'callbackName': callback,
              'placementID': rewarded ? topOnRewardUnit! : topOnUnit!,
              'requestMessage': '',
              'extraDic': {'publisher_revenue': 1},
            }),
          ),
          (_) {},
        );
        await tester.pump();
      }

      Future<void> sendAdEvent(String event) async {
        final ad = {
          'adUnitId': loadedUnit!,
          'adFormat': 'interstitial',
          'networkName': 'mock',
          'revenue': 0.01,
        };
        await messenger.handlePlatformMessage(
          cloudX.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(event, {'adUnitId': loadedUnit, 'ad': ad}),
          ),
          (_) {},
        );
        await tester.pump();
      }

      const endingFrame = Duration(milliseconds: 17);
      const transition = Duration(milliseconds: 350);
      final countdown = TPLaunchController.countdownDuration;
      final launch = find.byType(TPLaunchPage);
      final home = find.byType(TPHomePage);
      final overlay = find.byKey(const ValueKey('tp-onboarding-overlay'));

      await openApp(TPOnboardingManager.firstStep);
      await tester.pump(countdown + endingFrame);
      await tester.pump(transition);
      expect(overlay, findsOneWidget);
      expect(loadedUnit, isNull);
      expect(placements, isEmpty);

      await openApp(TPOnboardingManager.lastStep);
      await tester.pump(countdown + endingFrame);
      await tester.pump(transition);
      expect(overlay, findsOneWidget);
      expect(loadedUnit, isNull);
      expect(placements, isEmpty);

      await openApp(16);
      await tester.pump(countdown + endingFrame);
      await tester.pump(transition);
      await tester.pump();
      expect(loadedUnit, isNotNull);
      expect(home, findsOneWidget);
      expect(overlay, findsNothing);
      expect(placements, isEmpty);
      expect(find.byType(TPAccountDialog), findsNothing);

      await openApp(TPOnboardingManager.completedProgress);
      isReady = true;
      await sendAdEvent('OnInterstitialLoadedEvent');
      await tester.pump(countdown - const Duration(milliseconds: 1));
      expect(placements, isEmpty);
      expect(launch, findsOneWidget);
      await tester.pump(endingFrame);
      await tester.pump();
      expect(placements, ['_int']);
      expect(launch, findsOneWidget);
      expect(home, findsNothing);

      await sendAdEvent('OnInterstitialHiddenEvent');
      await tester.pump(transition);
      await tester.pump();
      expect(home, findsOneWidget);
      expect(overlay, findsNothing);
      expect(find.byType(TPAccountDialog), findsNothing);

      await openApp(TPOnboardingManager.completedProgress);
      await tester.pump(countdown - const Duration(milliseconds: 1));
      await sendTopOnEvent('interstitialAdDidFinishLoading');
      await tester.pump(endingFrame);
      expect(topOnUnit, isNotNull);
      expect(playedTopOnUnit, topOnUnit);
      expect(launch, findsOneWidget);
      expect(home, findsNothing);

      await sendTopOnEvent('interstitialAdDidClose');
      topOnPrices.complete('[]');
      topOnShowResult.complete('succeed');
      await tester.pump(transition);
      await tester.pump();
      expect(home, findsOneWidget);
      expect(find.byType(TPAccountDialog), findsNothing);

      const firstAdStep = TPOnboardingManager.firstAdStep;
      await openApp(firstAdStep);
      final preferences = await SharedPreferences.getInstance();
      final prize = (await TPGameProgress.load()).firstAdPrize;
      await tester.pump(countdown + endingFrame);
      await tester.pump(transition);
      await sendTopOnEvent('rewardedVideoDidFinishLoading', rewarded: true);

      final firstBonus = find.byKey(const ValueKey('tp-onboarding-next-6'));
      expect(firstBonus.hitTestable(), findsOneWidget);
      await tester.tap(firstBonus);
      await tester.pump();
      expect(playedRewards, [topOnRewardUnit]);
      expect(preferences.getDouble('tp_dolas_number'), 0.0);

      await sendTopOnEvent('rewardedVideoDidClose', rewarded: true);
      expect(topOnRewardShowResult.isCompleted, isFalse);
      expect(preferences.getDouble('tp_dolas_number'), prize);
      expect(
        preferences.getInt(TPOnboardingManager.progressKey),
        firstAdStep + 1,
      );

      await sendTopOnEvent('rewardedVideoDidClose', rewarded: true);
      topOnRewardShowResult.complete('succeed');
      await tester.pump();
      expect(preferences.getDouble('tp_dolas_number'), prize);
      expect(playedRewards, [topOnRewardUnit]);
    },
  );
}
