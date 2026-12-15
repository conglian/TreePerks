import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPGuide/TPOnboardingManager.dart';
import 'package:treeperks/TPTool/TPDailyCheckIn.dart';
import 'package:treeperks/TPTool/TPDiceProgress.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const balanceKey = 'tp_dolas_number';
  const earningsKey = 'tp_dolas_old_number';
  const quizAnswersKey = 'tp_onboarding_quiz_answered';
  const rewardedQuizAnswersKey = 'tp_onboarding_quiz_rewarded_answers';
  const quizCreditKey = 'tp_onboarding_quiz_credit';
  const firstAdCreditKey = 'tp_onboarding_first_ad_credit';
  const firstRewardStartedAtKey = 'tp_onboarding_first_reward_started_at';
  const legacyFirstRewardDeadlineKey = 'tp_onboarding_first_reward_deadline';
  const pendingCheckInKey = 'tp_onboarding_first_check_in_pending';

  Future<TPOnboardingManager> restore() async {
    final manager = TPOnboardingManager(repeatAfterCompletion: false);
    addTearDown(manager.dispose);
    await manager.restore();
    return manager;
  }

  test(
    'Guided Quiz pays each answer and advances after its animation',
    () async {
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: TPOnboardingManager.quizStep,
        balanceKey: 22.86,
        earningsKey: 22.86,
      });
      final preferences = await SharedPreferences.getInstance();
      final firstRun = await restore();
      final firstPayout = Completer<double>();
      final firstAnimation = Completer<void>();
      final firstClaim = firstRun.claimGuidedQuizAnswer(
        TPHomeStage.cash,
        8.14,
        (amount) {
          firstPayout.complete(amount);
          return firstAnimation.future;
        },
      );
      expect(await firstPayout.future, 8.14);
      expect(preferences.getDouble(balanceKey), 31);
      expect(preferences.getInt(rewardedQuizAnswersKey), 1);
      expect(firstRun.quizQuestionIndex, 0);
      await firstRun.claimGuidedQuizAnswer(TPHomeStage.cash, 8.14, (_) async {
        fail('The first reward was already claimed.');
      });
      expect(preferences.getDouble(balanceKey), 31);
      firstAnimation.complete();
      await firstClaim;
      expect(firstRun.quizQuestionIndex, 1);

      final resumed = await restore();
      expect(resumed.quizQuestionIndex, 1);
      final secondPayout = Completer<double>();
      final secondAnimation = Completer<void>();
      final secondClaim = resumed.claimGuidedQuizAnswer(TPHomeStage.cash, 8.5, (
        amount,
      ) {
        secondPayout.complete(amount);
        return secondAnimation.future;
      });
      expect(await secondPayout.future, 8.5);
      expect(preferences.getDouble(balanceKey), 39.5);
      expect(preferences.getDouble(earningsKey), 39.5);
      expect(preferences.getInt(rewardedQuizAnswersKey), 2);
      expect(resumed.currentStep, TPOnboardingManager.quizStep);
      secondAnimation.complete();
      await secondClaim;
      expect(resumed.currentStep, TPOnboardingManager.quizSettlementStep + 1);
      expect(preferences.containsKey(quizCreditKey), isFalse);
    },
  );

  test(
    'An interrupted per-answer reward resumes past the guided Quiz',
    () async {
      const pendingRewardKey = 'tp_home_pending_bubble_claim';
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: TPOnboardingManager.quizStep,
        balanceKey: 31.0,
        earningsKey: 31.0,
        rewardedQuizAnswersKey: 1,
        pendingRewardKey: jsonEncode({
          balanceKey: 39.5,
          earningsKey: 39.5,
          rewardedQuizAnswersKey: 2,
        }),
      });
      final preferences = await SharedPreferences.getInstance();
      final manager = await restore();
      expect(manager.currentStep, TPOnboardingManager.quizSettlementStep + 1);
      expect(preferences.getDouble(balanceKey), 39.5);
      expect(preferences.getDouble(earningsKey), 39.5);
      expect(preferences.containsKey(pendingRewardKey), isFalse);

      final resumed = await restore();
      expect(resumed.currentStep, TPOnboardingManager.quizSettlementStep + 1);
      expect(preferences.getDouble(balanceKey), 39.5);
    },
  );

  test(
    'Two guided answers resume and award the configured prize once',
    () async {
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: TPOnboardingManager.quizStep,
        balanceKey: 22.86,
        earningsKey: 22.86,
      });
      final preferences = await SharedPreferences.getInstance();
      final firstRun = await restore();
      expect(firstRun.quizQuestionIndex, 0);
      await firstRun.recordQuizAnswer();
      expect(firstRun.currentStep, TPOnboardingManager.quizStep);
      expect(preferences.getInt(quizAnswersKey), 1);

      final resumed = await restore();
      expect(resumed.quizQuestionIndex, 1);
      await resumed.recordQuizAnswer();
      expect(preferences.getInt(quizAnswersKey), 2);
      expect(resumed.currentStep, TPOnboardingManager.quizSettlementStep);
      final prize = resumed.quizPrize!;
      expect(prize, inInclusiveRange(8, 12));
      expect(preferences.getDouble(balanceKey), 22.86);

      await resumed.claimQuizPrize();
      await resumed.claimQuizPrize();
      expect(resumed.isQuizPrizeClaimed, isTrue);
      final expectedBalance = (2286 + (prize * 100).round()) / 100;
      expect(preferences.getDouble(balanceKey), expectedBalance);
      expect(preferences.getDouble(earningsKey), expectedBalance);
    },
  );

  test('The legacy second answer resumes at the reward step', () async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: TPOnboardingManager.quizStep,
      quizAnswersKey: 2,
    });
    final preferences = await SharedPreferences.getInstance();
    final manager = await restore();
    expect(manager.currentStep, TPOnboardingManager.quizSettlementStep);
    expect(
      preferences.getInt(TPOnboardingManager.progressKey),
      TPOnboardingManager.quizSettlementStep,
    );
    expect(manager.quizPrize, inInclusiveRange(8, 12));
    expect(manager.isQuizPrizeClaimed, isFalse);
    expect(preferences.getDouble(balanceKey), isNull);
  });

  test('An interrupted quiz credit resumes at the scan exactly once', () async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: TPOnboardingManager.quizSettlementStep,
      'tp_onboarding_quiz_prize': 10.0,
      quizCreditKey: ['3286', '3286'],
      balanceKey: 32.86,
      earningsKey: 22.86,
    });
    final preferences = await SharedPreferences.getInstance();
    final manager = await restore();
    expect(manager.currentStep, TPOnboardingManager.quizSettlementStep + 1);
    expect(preferences.getDouble(balanceKey), 32.86);
    expect(preferences.getDouble(earningsKey), 32.86);
    expect(preferences.containsKey(quizCreditKey), isFalse);

    final resumed = await restore();
    await resumed.claimQuizPrize();
    expect(resumed.currentStep, TPOnboardingManager.quizSettlementStep + 1);
    expect(preferences.getDouble(balanceKey), 32.86);
    expect(preferences.getDouble(earningsKey), 32.86);
  });

  test(
    'Two persisted first ad failures allow a skip with zero credit',
    () async {
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: TPOnboardingManager.firstAdStep,
        balanceKey: 1.25,
        earningsKey: 2.5,
      });
      final preferences = await SharedPreferences.getInstance();
      final firstRun = await restore();
      expect(firstRun.firstAdFailures, 0);
      expect(await firstRun.skipFirstAd(), isFalse);
      await firstRun.recordFirstAdFailure();

      final secondRun = await restore();
      expect(secondRun.firstAdFailures, 1);
      expect(secondRun.canSkipFirstAd, isFalse);
      expect(await secondRun.skipFirstAd(), isFalse);
      await secondRun.recordFirstAdFailure();

      final thirdRun = await restore();
      expect(thirdRun.firstAdFailures, 2);
      expect(thirdRun.canSkipFirstAd, isTrue);
      expect(await thirdRun.skipFirstAd(), isTrue);
      expect(thirdRun.currentStep, TPOnboardingManager.firstAdStep + 1);
      expect(thirdRun.canSkipFirstAd, isFalse);
      expect(await thirdRun.skipFirstAd(), isFalse);

      final resumed = await restore();
      expect(resumed.firstAdReward, 0);
      expect(resumed.currentStep, TPOnboardingManager.firstAdStep + 1);
      expect(preferences.getDouble(balanceKey), 1.25);
      expect(preferences.getDouble(earningsKey), 2.5);
      expect(preferences.containsKey(firstAdCreditKey), isFalse);
    },
  );

  test(
    'An interrupted first ad award restores its balance and shown amount',
    () async {
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: TPOnboardingManager.firstAdStep,
        'tp_onboarding_first_ad_reward': 22.86,
        firstAdCreditKey: ['2286', '2286'],
        balanceKey: 22.86,
      });
      final preferences = await SharedPreferences.getInstance();
      final manager = await restore();
      expect(manager.currentStep, TPOnboardingManager.firstAdStep + 1);
      expect(manager.firstAdReward, 22.86);
      expect(preferences.getDouble(balanceKey), 22.86);
      expect(preferences.getDouble(earningsKey), 22.86);
      expect(preferences.containsKey(firstAdCreditKey), isFalse);
    },
  );

  test('The first reward starts a 24-hour countdown and restores it', () async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: 7,
    });
    final preferences = await SharedPreferences.getInstance();
    final manager = await restore();
    expect(preferences.getInt(firstRewardStartedAtKey), isNull);
    final before = DateTime.now().millisecondsSinceEpoch;

    expect(await manager.advance(7), isTrue);
    expect(manager.currentStep, 8);
    final startedAt = preferences.getInt(firstRewardStartedAtKey)!;
    expect(
      startedAt,
      inInclusiveRange(before, DateTime.now().millisecondsSinceEpoch),
    );
    final deadline = manager.firstRewardDeadline!.millisecondsSinceEpoch;
    expect(deadline - startedAt, const Duration(hours: 24).inMilliseconds);

    SharedPreferences.resetStatic();
    final resumed = await restore();
    expect(resumed.currentStep, 8);
    expect(resumed.firstRewardDeadline!.millisecondsSinceEpoch, deadline);
  });

  test('The legacy first reward deadline preserves the elapsed time', () async {
    final startedAt = DateTime.now().subtract(const Duration(hours: 4));
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: 8,
      legacyFirstRewardDeadlineKey: startedAt
          .add(const Duration(hours: 3))
          .millisecondsSinceEpoch,
    });
    final expectedDeadline = startedAt
        .add(const Duration(hours: 24))
        .millisecondsSinceEpoch;
    final manager = await restore();
    expect(
      manager.firstRewardDeadline!.millisecondsSinceEpoch,
      expectedDeadline,
    );
    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getInt(firstRewardStartedAtKey),
      startedAt.millisecondsSinceEpoch,
    );

    SharedPreferences.resetStatic();
    final resumed = await restore();
    expect(
      resumed.firstRewardDeadline!.millisecondsSinceEpoch,
      expectedDeadline,
    );
  });

  test(
    'Onboarding finishes only after the final Official Notice closes',
    () async {
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: 11,
        balanceKey: 42.75,
        earningsKey: 42.75,
      });
      final preferences = await SharedPreferences.getInstance();
      final manager = await restore();
      expect(manager.currentStep, 11);
      expect(manager.isCompleted, isFalse);
      expect(TPOnboardingManager.hasCompleted(preferences), isFalse);

      expect(await manager.advance(11), isTrue);
      expect(manager.currentStep, TPOnboardingManager.advertiserStep);
      expect(manager.isCompleted, isFalse);
      expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
      expect(
        preferences.getInt(TPOnboardingManager.progressKey),
        TPOnboardingManager.advertiserStep,
      );
      expect(manager.shouldShowFirstCheckIn, isFalse);

      expect(await manager.advance(TPOnboardingManager.advertiserStep), isTrue);
      expect(manager.currentStep, TPOnboardingManager.lastStep);
      expect(manager.isCompleted, isFalse);
      expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
      expect(preferences.getInt(TPOnboardingManager.progressKey), 13);
      expect(manager.shouldShowFirstCheckIn, isFalse);

      expect(await manager.advance(TPOnboardingManager.lastStep), isTrue);
      expect(manager.currentStep, isNull);
      expect(manager.isCompleted, isTrue);
      expect(TPOnboardingManager.hasCompleted(preferences), isTrue);
      expect(
        preferences.getInt(TPOnboardingManager.progressKey),
        TPOnboardingManager.completedProgress,
      );
      expect(manager.shouldShowFirstCheckIn, isTrue);
      expect(await manager.advance(TPOnboardingManager.lastStep), isFalse);
      expect(preferences.getDouble(balanceKey), 42.75);
      expect(preferences.getDouble(earningsKey), 42.75);

      SharedPreferences.resetStatic();
      final resumed = await restore();
      expect(resumed.currentStep, isNull);
      expect(resumed.isCompleted, isTrue);
      expect(resumed.shouldShowFirstCheckIn, isTrue);
    },
  );

  for (final step in [12, 13]) {
    test('A stored step $step resumes without completing onboarding', () async {
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: step,
      });
      final preferences = await SharedPreferences.getInstance();
      expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
      final manager = await restore();
      expect(manager.currentStep, step);
      expect(manager.isCompleted, isFalse);
      expect(preferences.getInt(TPOnboardingManager.progressKey), step);
      expect(manager.shouldShowFirstCheckIn, isFalse);

      SharedPreferences.resetStatic();
      final resumed = await restore();
      expect(resumed.currentStep, step);
      expect(resumed.isCompleted, isFalse);
    });
  }

  for (final step in [14, 15, 16]) {
    test(
      'The retired step $step completes and preserves existing progress',
      () async {
        const dice = ['2', '7', '2', '0', '6'];
        SharedPreferences.setMockInitialValues({
          TPOnboardingManager.progressKey: step,
          balanceKey: 42.75,
          earningsKey: 52.75,
          TPDiceProgress.storageKey: dice,
        });
        final preferences = await SharedPreferences.getInstance();
        expect(TPOnboardingManager.hasCompleted(preferences), isTrue);
        final alreadyCheckedIn = step.isEven;
        if (alreadyCheckedIn) {
          expect(
            await TPDailyCheckIn.claim(preferences, DateTime.now()),
            isTrue,
          );
        }
        final checkInBefore = preferences.getStringList(
          TPDailyCheckIn.recordKey,
        );
        final manager = await restore();
        expect(manager.currentStep, isNull);
        expect(manager.isCompleted, isTrue);
        expect(TPOnboardingManager.hasCompleted(preferences), isTrue);
        expect(preferences.getInt(TPOnboardingManager.progressKey), 17);
        expect(manager.shouldShowFirstCheckIn, !alreadyCheckedIn);
        expect(preferences.getDouble(balanceKey), 42.75);
        expect(preferences.getDouble(earningsKey), 52.75);
        expect(preferences.getStringList(TPDiceProgress.storageKey), dice);
        expect(
          preferences.getStringList(TPDailyCheckIn.recordKey),
          checkInBefore,
        );
      },
    );
  }

  test('A Home check-in suppresses the saved first check-in prompt', () async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: 17,
      pendingCheckInKey: true,
    });
    final preferences = await SharedPreferences.getInstance();
    final completed = await restore();
    expect(completed.isCompleted, isTrue);
    expect(completed.shouldShowFirstCheckIn, isTrue);
    await completed.dismissFirstCheckIn();

    final today = DateTime(2026, 12, 11);
    expect(await TPDailyCheckIn.claim(preferences, today), isTrue);
    final resumed = await restore();
    expect(TPOnboardingManager.hasCompleted(preferences), isTrue);
    expect(resumed.isCompleted, isTrue);
    expect(resumed.shouldShowFirstCheckIn, isFalse);
    expect(await resumed.claimFirstCheckIn(), isFalse);
    expect(TPDailyCheckIn.read(preferences, today).day, 1);
  });
}
