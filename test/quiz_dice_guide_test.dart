import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPDialog/TPQuizDialogs.dart';
import 'package:treeperks/TPDialog/TPRewardDialogs.dart';
import 'package:treeperks/TPGuide/TPOnboardingFlow.dart';
import 'package:treeperks/TPGuide/TPOnboardingManager.dart';
import 'package:treeperks/TPGuide/TPOnboardingWidgets.dart';
import 'package:treeperks/TPTool/TPAdManger.dart';
import 'package:treeperks/TPTool/TPDailyCheckIn.dart';
import 'package:treeperks/TPTool/TPDiceProgress.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';
import 'package:treeperks/TPTool/TPQuizQuestionBank.dart';
import 'package:treeperks/TPTool/TPText.dart';

final _guide = find.byKey(
  const ValueKey('tp-quiz-first-dice-guide'),
  skipOffstage: false,
);
final _reward = find.byType(TPQuizDialog);
final _payout = find.byType(TPEarningsAnimation);
final _close = find.byKey(const ValueKey('tp-quiz-reward-close'));

void main() {
  testWidgets('The first earned die is guided after the Quiz payout', (
    tester,
  ) async {
    final preferences = await _prepare(tester);
    final dice = TPDiceProgress.instance;
    final ads = TPPigAds();
    if (!ads.skipAd) await _prepareRewardedAd(tester);
    await _openQuiz(tester);
    expect(dice.quizCorrectAnswers, 2);
    expect(_guide, findsNothing);

    await _answer(tester, correct: true);
    expect(_reward, findsOneWidget);
    expect(dice.quizCorrectAnswers, 3);
    expect(dice.throwsLeft, TPDiceProgress.initialThrows + 1);
    expect(_guide, findsNothing);
    final amount = tester.widget<TPQuizDialog>(_reward).rewardAmount;
    expect(amount, greaterThan(0));

    await tester.tap(find.byKey(const ValueKey('tp-quiz-dialog-claim')));
    await tester.pump();
    if (!ads.skipAd) {
      expect(_reward, findsOneWidget);
      expect(_guide, findsNothing);
      await _sendRewardedAdEvent(tester, 'Hidden');
    }
    await tester.pump();
    expect(_reward, findsNothing);
    expect(_payout, findsOneWidget);
    expect(_guide, findsNothing);
    expect(
      preferences.getDouble(TPLocalProvider.instance.tp_dolas_numberName),
      closeTo(amount, .001),
    );

    await tester.pumpAndSettle();
    expect(_payout, findsNothing);
    expect(_guide.hitTestable(), findsOneWidget);
    expect(preferences.getBool(TPDiceProgress.quizDiceGuideSeenKey), isTrue);
    expect(find.byType(TPOnboardingGuideMask), findsNothing);

    await tester.tap(_guide.hitTestable());
    await tester.pumpAndSettle();
    expect(_guide, findsNothing);
    expect(
      find.byKey(const ValueKey('tp-dice-throw')).hitTestable(),
      findsOneWidget,
    );
    expect(
      preferences.getInt(TPOnboardingManager.progressKey),
      TPOnboardingManager.completedProgress,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await _openQuiz(tester);
    expect(dice.quizCorrectAnswers, 3);
    expect(_guide, findsNothing);

    await dice.recordCorrectAnswer();
    await dice.recordCorrectAnswer();
    expect(dice.quizCorrectAnswers, 5);
    expect(_guide, findsNothing);
    await _answer(tester, correct: true);
    await tester.tap(_close);
    await tester.pumpAndSettle();
    expect(dice.quizCorrectAnswers, 6);
    expect(dice.throwsLeft, TPDiceProgress.initialThrows + 2);
    expect(_reward, findsNothing);
    expect(_guide, findsNothing);
  });

  testWidgets('A wrong answer cannot start the first earned die guide', (
    tester,
  ) async {
    final preferences = await _prepare(tester);
    await _openQuiz(tester);

    await _answer(tester, correct: false);
    expect(_reward, findsOneWidget);
    await tester.tap(_close);
    await tester.pumpAndSettle();
    expect(TPDiceProgress.instance.quizCorrectAnswers, 2);
    expect(_guide, findsNothing);

    await _answer(tester, correct: true);
    expect(_reward, findsOneWidget);
    expect(_guide, findsNothing);
    await tester.tap(_close);
    await tester.pumpAndSettle();
    expect(_reward, findsNothing);
    expect(_payout, findsNothing);
    expect(_guide.hitTestable(), findsOneWidget);
    expect(
      preferences.getDouble(TPLocalProvider.instance.tp_dolas_numberName),
      0,
    );
  });

  testWidgets('Quiz restores an earned die guide that has never been shown', (
    tester,
  ) async {
    final preferences = await _prepare(tester, correctAnswers: 3);
    expect(preferences.getBool(TPDiceProgress.quizDiceGuideSeenKey), isNull);

    await _openQuiz(tester);
    expect(_reward, findsNothing);
    expect(_guide.hitTestable(), findsOneWidget);
    expect(preferences.getBool(TPDiceProgress.quizDiceGuideSeenKey), isTrue);
  });
}

Future<SharedPreferences> _prepare(
  WidgetTester tester, {
  int correctAnswers = 2,
}) async {
  final local = TPLocalProvider.instance;
  final throws =
      TPDiceProgress.initialThrows +
      correctAnswers ~/ TPDiceProgress.correctAnswersPerThrow;
  SharedPreferences.setMockInitialValues({
    TPOnboardingManager.progressKey: TPOnboardingManager.completedProgress,
    TPDiceProgress.storageKey: ['$throws', '0', '0', '0', '$correctAnswers'],
    local.tp_dolas_numberName: 0.0,
  });
  final preferences = await SharedPreferences.getInstance();
  await TPDailyCheckIn.claim(preferences, DateTime.now());
  local.restoreDollarBalance(preferences);
  local.restoreTreeLevel(preferences);
  await tester.binding.setSurfaceSize(const Size(375, 812));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  return preferences;
}

Future<void> _openQuiz(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(home: TPOnboardingFlow(repeatAfterCompletion: false)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('tp-tab-quiz')));
  await tester.pumpAndSettle();
}

Future<void> _answer(WidgetTester tester, {required bool correct}) async {
  final bank = TPQuizQuestionBank.decode(
    Uint8List.sublistView(await rootBundle.load(TPQuizQuestionBank.asset)),
  );
  final prompt = tester
      .widget<TPText>(find.byKey(const ValueKey('tp-quiz-question')))
      .text;
  final question = bank.firstWhere((question) => question.prompt == prompt);
  final index = correct ? question.correctIndex : 1 - question.correctIndex;
  await tester.tap(
    find.byKey(ValueKey('tp-quiz-answer-${index == 0 ? 'a' : 'b'}')),
  );
  await tester.pumpAndSettle();
}

const _cloudX = MethodChannel('cloudx_flutter_sdk');

Future<void> _prepareRewardedAd(WidgetTester tester) async {
  const connectivity = MethodChannel('dev.fluttercommunity.plus/connectivity');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(connectivity, (_) async => 'wifi');
  messenger.setMockMethodCallHandler(
    _cloudX,
    (call) async => switch (call.method) {
      'isInitialized' => false,
      'initialize' => {'success': true},
      'isRewardedReady' => true,
      'loadRewarded' || 'showRewarded' => null,
      _ => throw MissingPluginException(call.method),
    },
  );
  addTearDown(() {
    messenger.setMockMethodCallHandler(_cloudX, null);
    messenger.setMockMethodCallHandler(connectivity, null);
  });
  expect((await CloudX.initialize(appKey: 'test')).success, isTrue);
  TPPigAds().preloadForLaunch('cloudx', interstitial: false);
  await _sendRewardedAdEvent(tester, 'Loaded');
}

Future<void> _sendRewardedAdEvent(WidgetTester tester, String event) async {
  final id = TPPigAds().psPigAdModel!.rv
      .firstWhere((ad) => ad.platform == 'cloudx')
      .unitId;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    _cloudX.name,
    const StandardMethodCodec().encodeMethodCall(
      MethodCall('OnRewarded${event}Event', {
        'adUnitId': id,
        'ad': {
          'adUnitId': id,
          'adFormat': 'rewarded',
          'networkName': 'mock',
          'revenue': 0.01,
        },
      }),
    ),
    (_) {},
  );
  await tester.pump();
}
