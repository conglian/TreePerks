import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../TPTool/TPDailyCheckIn.dart';
import '../TPTool/TPDiceProgress.dart';
import '../TPTool/TPGameProgress.dart';
import '../TPTool/TPHomeProgress.dart';
import '../TPTool/TPLocalProvider.dart';
import '../TPTool/TPLogger.dart';

class TPOnboardingManager extends ChangeNotifier {
  TPOnboardingManager({this.repeatAfterCompletion = true});

  static const firstStep = 1;
  static const firstAdStep = 6;
  static const quizStep = 9;
  static const quizSettlementStep = 10;
  static const quizQuestionCount = 2;
  static const firstRewardEstimateDuration = Duration(hours: 24);
  static const _firstAdSkipThreshold = 2;
  static const advertiserStep = 12;
  static const lastStep = 13;
  // 保留旧版的完成存档值。旧第 14–16 步也已经关闭解锁通知。
  static const completedProgress = 17;
  static const progressKey = 'tp_onboarding_step';
  static const _quizAnswersKey = 'tp_onboarding_quiz_answered';
  static const _quizRewardedAnswersKey = 'tp_onboarding_quiz_rewarded_answers';
  static const _quizPrizeKey = 'tp_onboarding_quiz_prize';
  static const _quizCreditKey = 'tp_onboarding_quiz_credit';
  static const _firstAdCreditKey = 'tp_onboarding_first_ad_credit';
  static const _firstAdFailuresKey = 'tp_onboarding_first_ad_failures';
  static const _firstAdRewardKey = 'tp_onboarding_first_ad_reward';
  static const _firstRewardStartedAtKey =
      'tp_onboarding_first_reward_started_at';
  static const _firstRewardDeadlineKey = 'tp_onboarding_first_reward_deadline';
  static const _firstRewardStep = 8;
  static const _unlockPlayerCountKey = 'tp_onboarding_unlock_player_count';
  static const _firstCheckInPendingKey = 'tp_onboarding_first_check_in_pending';
  static const _firstCheckInClaimedOnKey = 'tp_daily_check_in_day_one_date';

  /// 读取已保存的新手流程完成状态，供启动页判断是否可以播放广告。
  static bool hasCompleted(SharedPreferences preferences) {
    final saved = preferences.getInt(progressKey);
    return saved != null && saved > lastStep && saved <= completedProgress;
  }

  final bool repeatAfterCompletion;
  int? _position;
  int _quizAnswers = 0;
  int _firstAdFailures = 0;
  double? _firstAdReward;
  double? quizPrize;
  DateTime? firstRewardDeadline;
  bool _quizPrizeClaimed = false;
  int unlockPlayerCount = 3000;
  bool _firstCheckInPending = false;
  bool _claimingCheckIn = false;
  bool _advancing = false;
  bool _disposed = false;

  int? get currentStep => isCompleted ? null : _position;
  bool get isCompleted => _position == completedProgress;
  int get quizQuestionIndex => _quizAnswers;
  int get firstAdFailures => _firstAdFailures;
  bool get canSkipFirstAd =>
      currentStep == firstAdStep && _firstAdFailures >= _firstAdSkipThreshold;
  double? get firstAdReward => _firstAdReward;
  bool get isQuizPrizeClaimed => _quizPrizeClaimed;
  bool get shouldShowFirstCheckIn => isCompleted && _firstCheckInPending;

  Future<void> restore() async {
    var position = firstStep;
    try {
      final preferences = await SharedPreferences.getInstance();
      TPLocalProvider.instance.restorePaymentSelection(preferences);
      final saved = preferences.getInt(progressKey);
      if (saved != null && saved >= firstStep && saved <= completedProgress) {
        position = saved;
      }
      _firstAdFailures = max(0, preferences.getInt(_firstAdFailuresKey) ?? 0);
      final savedFirstReward = preferences.get(_firstAdRewardKey);
      _firstAdReward = savedFirstReward is num && savedFirstReward.isFinite
          ? savedFirstReward.toDouble()
          : null;
      if (position == firstAdStep &&
          preferences.containsKey(_firstAdCreditKey)) {
        if (await _applyCashCredit(preferences, _firstAdCreditKey) &&
            await preferences.setInt(progressKey, firstAdStep + 1)) {
          position++;
        }
      }
      if (position > firstAdStep &&
          preferences.containsKey(_firstAdCreditKey)) {
        await preferences.remove(_firstAdCreditKey);
      }
      if (position >= quizStep && position < completedProgress) {
        if (position == quizStep) {
          await TPHomeProgress.restorePendingClaim(preferences);
        }
        final rewarded = preferences.getInt(_quizRewardedAnswersKey);
        final answered =
            (position == quizStep
                    ? rewarded ?? preferences.getInt(_quizAnswersKey) ?? 0
                    : quizQuestionCount)
                .clamp(0, quizQuestionCount);
        _quizAnswers = answered.clamp(0, quizQuestionCount - 1);
        await TPDiceProgress.instance.syncOnboardingQuizAnswers(answered);
        if (position == quizStep && answered == quizQuestionCount) {
          // 逐题奖励已到账时，跳过旧版的汇总奖励步骤。
          final next = rewarded == null
              ? quizSettlementStep
              : quizSettlementStep + 1;
          if (next == quizSettlementStep) {
            quizPrize = await _loadQuizPrize(preferences);
          }
          if (await preferences.setInt(progressKey, next)) position = next;
        }
      }
      if (position == _firstRewardStep) {
        firstRewardDeadline = await _loadFirstRewardDeadline(preferences);
      }
      if (position == quizSettlementStep) {
        quizPrize ??= await _loadQuizPrize(preferences);
        _quizPrizeClaimed =
            preferences.containsKey(_quizCreditKey) &&
            await _applyCashCredit(preferences, _quizCreditKey);
        if (_quizPrizeClaimed &&
            await preferences.setInt(progressKey, quizSettlementStep + 1)) {
          position = quizSettlementStep + 1;
        }
      }
      if (position > quizSettlementStep &&
          preferences.containsKey(_quizCreditKey)) {
        await preferences.remove(_quizCreditKey);
      }
      if (position == lastStep) await _loadNoticePlayerCount(preferences);
      if (position > lastStep && position < completedProgress) {
        await _saveCompletion(preferences);
        position = completedProgress;
      }
      _firstCheckInPending =
          preferences.getBool(_firstCheckInPendingKey) == true &&
          !TPDailyCheckIn.hasStarted(preferences);
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to restore onboarding progress',
        error: error,
        stackTrace: stackTrace,
      );
    }

    if (_disposed) return;
    _position = position == completedProgress && repeatAfterCompletion
        ? firstStep
        : position;
    notifyListeners();
  }

  /// 仅记录首条激励广告未成功展示的实际尝试。
  Future<void> recordFirstAdFailure() async {
    if (_disposed || _advancing || currentStep != firstAdStep) return;
    _advancing = true;
    try {
      final preferences = await SharedPreferences.getInstance();
      final failures = _firstAdFailures + 1;
      if (!await preferences.setInt(_firstAdFailuresKey, failures)) return;
      if (_disposed) return;
      _firstAdFailures = failures;
      notifyListeners();
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to save the first ad retry count',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      _advancing = false;
    }
  }

  Future<bool> skipFirstAd() => _advance(firstAdStep, skippingFirstAd: true);

  /// 逐题结算奖励并保存进度，发奖动画结束后进入下一题或下一步。
  Future<void> claimGuidedQuizAnswer(
    TPHomeStage stage,
    double prize,
    Future<void> Function(double amount) showPayout,
  ) async {
    if (_disposed || _advancing || currentStep != quizStep) return;
    final answered = _quizAnswers + 1;
    _advancing = true;
    try {
      final preferences = await SharedPreferences.getInstance();
      await TPHomeProgress.restorePendingClaim(preferences);
      if (_disposed) return;
      final rewarded = preferences.getInt(_quizRewardedAnswersKey) ?? 0;
      if (rewarded < answered) {
        final local = TPLocalProvider.instance;
        local.restoreDollarBalance(preferences);
        local.restoreTreeLevel(preferences);
        final reward = await TPHomeProgress.settleReward(
          stage,
          prize,
          onboardingQuizRecord: MapEntry(_quizRewardedAnswersKey, answered),
        );
        if (reward == null || _disposed) return;
        await showPayout(reward.displayAmount);
      }
      if (_disposed) return;
      await TPDiceProgress.instance.syncOnboardingQuizAnswers(answered);
      if (answered == quizQuestionCount &&
          !await preferences.setInt(progressKey, quizSettlementStep + 1)) {
        ASLogger.instance.warning(
          'Unable to advance after guided Quiz rewards',
        );
        return;
      }
      if (_disposed) return;
      if (answered < quizQuestionCount) {
        _quizAnswers = answered;
      } else {
        _position = quizSettlementStep + 1;
      }
      notifyListeners();
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to claim the guided Quiz reward',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      _advancing = false;
    }
  }

  /// 记录旧版新手答题进度，供已有汇总奖励存档恢复。
  Future<void> recordQuizAnswer({Future<void>? feedback}) async {
    if (_disposed || _advancing || currentStep != quizStep) return;
    final answered = _quizAnswers + 1;
    _advancing = true;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!await preferences.setInt(_quizAnswersKey, answered)) {
        ASLogger.instance.warning('Unable to save onboarding quiz progress');
        return;
      }
      await TPDiceProgress.instance.syncOnboardingQuizAnswers(answered);
      await feedback;
      if (_disposed) return;
      if (answered < quizQuestionCount) {
        _quizAnswers = answered;
        notifyListeners();
      }
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to save onboarding quiz progress',
        error: error,
        stackTrace: stackTrace,
      );
      return;
    } finally {
      _advancing = false;
    }
    if (answered == quizQuestionCount) await advance(quizStep);
  }

  /// 领取两道引导题的结算奖励。
  Future<void> claimQuizPrize() async {
    if (_disposed ||
        _advancing ||
        _quizPrizeClaimed ||
        currentStep != quizSettlementStep) {
      return;
    }
    _advancing = true;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!await _applyCashCredit(
        preferences,
        _quizCreditKey,
        prize: quizPrize,
      )) {
        ASLogger.instance.warning('Unable to save the onboarding quiz reward');
        return;
      }
      if (_disposed) return;
      _quizPrizeClaimed = true;
      notifyListeners();
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to save the onboarding quiz reward',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      _advancing = false;
    }
  }

  Future<bool> advance(int step, {double? firstAdPrize}) =>
      _advance(step, firstAdPrize: firstAdPrize);

  Future<bool> _advance(
    int step, {
    double? firstAdPrize,
    bool skippingFirstAd = false,
  }) async {
    if (_disposed || _advancing || currentStep != step) return false;
    _advancing = true;
    final next = step == lastStep ? completedProgress : step + 1;

    try {
      final preferences = await SharedPreferences.getInstance();
      if (step == firstAdStep) {
        final hasCredit = preferences.containsKey(_firstAdCreditKey);
        if (skippingFirstAd && (!canSkipFirstAd || hasCredit)) return false;
        if (!hasCredit) {
          final reward = skippingFirstAd ? 0.0 : firstAdPrize;
          if (reward == null || !reward.isFinite || reward < 0) return false;
          if (!await preferences.setDouble(_firstAdRewardKey, reward)) {
            return false;
          }
          _firstAdReward = reward;
        }
        if (!skippingFirstAd &&
            !await _applyCashCredit(
              preferences,
              _firstAdCreditKey,
              prize: firstAdPrize,
            )) {
          ASLogger.instance.warning('Unable to save the first ad reward');
          return false;
        }
      }
      if (step == quizStep) quizPrize = await _loadQuizPrize(preferences);
      if (step == quizSettlementStep && !_quizPrizeClaimed) return false;
      if (next == _firstRewardStep) {
        firstRewardDeadline = await _loadFirstRewardDeadline(preferences);
      }
      if (next == lastStep) await _loadNoticePlayerCount(preferences);
      if (next == completedProgress) {
        if (!await _saveCompletion(preferences)) return false;
      } else if (!await preferences.setInt(progressKey, next)) {
        ASLogger.instance.warning('Unable to save onboarding progress');
        return false;
      }
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to save onboarding progress',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    } finally {
      _advancing = false;
    }

    if (_disposed) return false;
    _position = next;
    notifyListeners();
    return true;
  }

  Future<bool> _saveCompletion(SharedPreferences preferences) async {
    final pending = !TPDailyCheckIn.hasStarted(preferences);
    if (!await preferences.setBool(_firstCheckInPendingKey, pending) ||
        !await preferences.setInt(progressKey, completedProgress)) {
      ASLogger.instance.warning('Unable to save onboarding completion');
      return false;
    }
    _firstCheckInPending = pending;
    return true;
  }

  Future<void> _loadNoticePlayerCount(SharedPreferences preferences) async {
    final saved = preferences.getInt(_unlockPlayerCountKey);
    unlockPlayerCount = saved ?? 3000 + Random().nextInt(2001);
    if (saved == null) {
      await preferences.setInt(_unlockPlayerCountKey, unlockPlayerCount);
    }
  }

  Future<DateTime> _loadFirstRewardDeadline(
    SharedPreferences preferences,
  ) async {
    var startedAt = preferences.getInt(_firstRewardStartedAtKey);
    if (startedAt == null) {
      final legacyDeadline = preferences.getInt(_firstRewardDeadlineKey);
      // 从旧版三小时截止时间推回起点，升级后保留已经过去的时间。
      startedAt = legacyDeadline == null
          ? DateTime.now().millisecondsSinceEpoch
          : legacyDeadline - const Duration(hours: 3).inMilliseconds;
      if (!await preferences.setInt(_firstRewardStartedAtKey, startedAt)) {
        ASLogger.instance.warning('Unable to save the first reward start time');
      }
    }
    return DateTime.fromMillisecondsSinceEpoch(
      startedAt,
    ).add(firstRewardEstimateDuration);
  }

  Future<double> _loadQuizPrize(SharedPreferences preferences) async {
    final saved = preferences.getDouble(_quizPrizeKey);
    if (saved != null) return saved;
    final config = await TPGameProgress.load();
    final balance = preferences.get(
      TPLocalProvider.instance.tp_dolas_numberName,
    );
    final prize = config.moneyPrize(balance is num ? balance : 0) ?? 0.0;
    if (!await preferences.setDouble(_quizPrizeKey, prize)) {
      throw StateError('Unable to save the quiz reward amount');
    }
    return prize;
  }

  Future<bool> _applyCashCredit(
    SharedPreferences preferences,
    String creditKey, {
    double? prize,
  }) async {
    final local = TPLocalProvider.instance;
    final balanceKeys = [
      local.tp_dolas_numberName,
      local.tp_dolas_old_numberName,
    ];
    var targets = preferences.getStringList(creditKey);
    if (targets == null) {
      if (prize == null) return false;
      // 先保存目标余额。进程中途退出时可重写同一余额，不会重复发奖。
      targets = [
        for (final key in balanceKeys)
          (((preferences.get(key) as num? ?? 0) * 100).round() +
                  (prize * 100).round())
              .toString(),
      ];
      if (!await preferences.setStringList(creditKey, targets)) {
        return false;
      }
    }
    for (final (index, key) in balanceKeys.indexed) {
      if (!await preferences.setDouble(key, int.parse(targets[index]) / 100)) {
        return false;
      }
    }
    local.restoreDollarBalance(preferences);
    return true;
  }

  /// 记录首次签到已领取的本地日期，重复点击只处理一次。
  Future<bool> claimFirstCheckIn() async {
    if (!shouldShowFirstCheckIn || _claimingCheckIn) return false;
    _claimingCheckIn = true;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (TPDailyCheckIn.hasStarted(preferences)) return true;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      return await preferences.setString(
        _firstCheckInClaimedOnKey,
        today.toIso8601String().split('T').first,
      );
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to save the first check-in',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    } finally {
      _claimingCheckIn = false;
    }
  }

  /// 领取或关闭弹窗后结束本次自动提示。
  Future<void> dismissFirstCheckIn() async {
    _firstCheckInPending = false;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (TPDailyCheckIn.hasStarted(preferences)) {
        await preferences.remove(_firstCheckInPendingKey);
      }
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to clear the first check-in prompt',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
