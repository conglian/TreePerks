import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'TPDailyCheckIn.dart';
import 'TPGameProgress.dart';
import 'TPLocalProvider.dart';
import 'TPPaymentConfig.dart';

enum TPHomeStage {
  cash,
  redApple,
  withdrawal,
  goldApple;

  bool get isApple => this == redApple || this == goldApple;

  int get treeLevel => switch (this) {
    cash => 0,
    redApple || withdrawal => 1,
    goldApple => 2,
  };

  static TPHomeStage current(TPLocalProvider local) {
    if (local.tp_tx_ing_status) return withdrawal;
    if (local.tp_pig_level >= 2) return goldApple;
    if (local.tp_pig_level == 1 ||
        local.tp_dolas_number >= TPHomeProgress.cashTreeLimit) {
      return redApple;
    }
    return cash;
  }
}

/// Applies home rewards to the existing local balance and tree progress.
class TPHomeProgress {
  static const cashTreeLimit = 99.0;
  static const redAppleGoal = 10;
  static const goldAppleGoal = 5;
  static const timedBubbleReadyKey = 'tp_home_bubble_ready_at';
  static const birdsCollectedKey = 'tp_home_birds_collected';
  static const _pendingClaimKey = 'tp_home_pending_bubble_claim';

  static double? reward(TPGameProgress config, TPHomeStage stage) {
    final local = TPLocalProvider.instance;
    final amount = local.tp_pig_level_index;
    return switch (stage) {
      TPHomeStage.cash => config.moneyPrize(
        local.tp_dolas_number,
        useNextTierInGaps: true,
      ),
      TPHomeStage.redApple =>
        amount <= 0
            ? config.firstApplePrize
            : config.applePrize(amount, useNextTierInGaps: true),
      TPHomeStage.goldApple =>
        amount <= 0
            ? config.firstGoldPrize
            : config.goldPrize(amount, useNextTierInGaps: true),
      TPHomeStage.withdrawal => null,
    };
  }

  static double remaining(TPHomeStage stage, TPLocalProvider local) =>
      switch (stage) {
        TPHomeStage.cash => max(0, cashTreeLimit - local.tp_dolas_number),
        TPHomeStage.redApple => max(0, redAppleGoal - local.tp_pig_level_index),
        TPHomeStage.goldApple => max(
          0,
          goldAppleGoal - local.tp_pig_level_index,
        ),
        TPHomeStage.withdrawal => 0,
      };

  static bool isRedAppleAtCap(TPHomeStage stage) =>
      stage == TPHomeStage.redApple &&
      TPLocalProvider.instance.tp_pig_level_index >= redAppleGoal;

  /// 苹果集满后仍从最后一档取奖励，实际到账在结算时限制。
  static double? offer(TPGameProgress config, TPHomeStage stage) {
    final left = remaining(stage, TPLocalProvider.instance);
    if (stage.isApple && _round(left) == 0) {
      final sampled = config.lastApplePrize(
        golden: stage == TPHomeStage.goldApple,
      );
      return sampled != null && sampled > 0 ? sampled : null;
    }
    final prize = reward(config, stage);
    if (prize == null) return null;
    final collectible = _round(min(prize, left));
    return collectible > 0 ? collectible : null;
  }

  static String rewardLabel(TPHomeStage stage, double amount) =>
      stage == TPHomeStage.cash
      ? TPPaymentConfig.money(amount)
      : '+${amount % 1 == 0 ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2)}';

  static String? appleAsset(TPHomeStage stage) => switch (stage) {
    TPHomeStage.redApple => 'assets/image/dialog/event/red_apple.png',
    TPHomeStage.goldApple => 'assets/image/dialog/event/gold_apple.png',
    _ => null,
  };

  static Future<double> grant(
    TPHomeStage stage,
    double prize, {
    Duration? restartBubbleAfter,
    int? birdChestCount,
    DateTime? daySevenCheckIn,
    MapEntry<String, List<String>>? diceWheelRecord,
  }) async {
    final reward = await settleReward(
      stage,
      prize,
      restartBubbleAfter: restartBubbleAfter,
      birdChestCount: birdChestCount,
      daySevenCheckIn: daySevenCheckIn,
      diceWheelRecord: diceWheelRecord,
    );
    return reward?.credited ?? 0;
  }

  /// 记录有效领取和实际到账。集满时仍可展示本次抽中的苹果奖励。
  static Future<({double credited, double displayAmount})?> settleReward(
    TPHomeStage stage,
    double prize, {
    Duration? restartBubbleAfter,
    int? birdChestCount,
    DateTime? daySevenCheckIn,
    MapEntry<String, List<String>>? diceWheelRecord,
    MapEntry<String, int>? onboardingQuizRecord,
  }) async {
    if (!prize.isFinite || prize <= 0) return null;
    final preferences = await SharedPreferences.getInstance();
    await restorePendingClaim(preferences);
    if (birdChestCount != null &&
        (preferences.getInt(birdsCollectedKey) ?? 0) < birdChestCount) {
      return null;
    }
    final checkIn = daySevenCheckIn == null
        ? null
        : TPDailyCheckIn.read(preferences, daySevenCheckIn);
    if (checkIn != null && (checkIn.day != 7 || checkIn.claimedToday)) {
      return null;
    }
    final now = DateTime.now();
    if (restartBubbleAfter != null) {
      final readyAt = preferences.getInt(timedBubbleReadyKey);
      if (readyAt == null || readyAt > now.millisecondsSinceEpoch) return null;
    }
    final local = TPLocalProvider.instance;
    if (TPHomeStage.current(local) != stage) return null;
    final left = remaining(stage, local);
    final amount = _round(min(prize, left));
    if (amount <= 0 && !(stage.isApple && _round(left) == 0)) return null;
    final nextBubbleDeadline = restartBubbleAfter == null
        ? null
        : now.add(restartBubbleAfter).millisecondsSinceEpoch;
    final appleGoal = stage == TPHomeStage.goldApple
        ? goldAppleGoal
        : redAppleGoal;
    final currentApples = local.tp_pig_level_index;
    final nextApples = _round(
      min(appleGoal.toDouble(), currentApples + amount),
    );
    final changes = <String, Object>{
      if (stage == TPHomeStage.cash)
        ..._dollarRewardChanges(preferences, amount)
      else if (nextApples != currentApples)
        local.tp_pig_level_indexName: nextApples,
    };

    if (nextBubbleDeadline == null &&
        birdChestCount == null &&
        checkIn == null &&
        diceWheelRecord == null &&
        onboardingQuizRecord == null) {
      if (changes.isNotEmpty) await _saveReward(preferences, changes);
    } else {
      // Store absolute values so an interrupted claim can be replayed once.
      if (nextBubbleDeadline != null) {
        changes[timedBubbleReadyKey] = nextBubbleDeadline;
      }
      if (birdChestCount != null) changes[birdsCollectedKey] = 0;
      if (checkIn != null && daySevenCheckIn != null) {
        changes[TPDailyCheckIn.recordKey] = checkIn.recordFor(daySevenCheckIn);
      }
      if (diceWheelRecord != null) {
        changes[diceWheelRecord.key] = diceWheelRecord.value;
      }
      if (onboardingQuizRecord != null) {
        changes[onboardingQuizRecord.key] = onboardingQuizRecord.value;
      }
      await _commitClaim(preferences, changes);
    }
    return (credited: amount, displayAmount: amount > 0 ? amount : prize);
  }

  /// 发放排行榜已展示的美元奖励，苹果树阶段也只增加美元余额。
  static Future<double> grantRankDollars(double prize) async {
    if (!prize.isFinite || prize <= 0) return 0;
    final amount = _round(prize);
    if (amount <= 0) return 0;
    final preferences = await SharedPreferences.getInstance();
    await restorePendingClaim(preferences);
    await _commitClaim(preferences, _dollarRewardChanges(preferences, amount));
    return amount;
  }

  static Map<String, num> _dollarRewardChanges(
    SharedPreferences preferences,
    double amount,
  ) {
    final local = TPLocalProvider.instance;
    final balance = _round(local.tp_dolas_number + amount);
    final savedLifetime = preferences.get(local.tp_dolas_old_numberName);
    final lifetime = savedLifetime is num && savedLifetime.isFinite
        ? savedLifetime.toDouble()
        : 0.0;
    return {
      local.tp_dolas_numberName: balance,
      local.tp_dolas_old_numberName: _round(lifetime + amount),
      if (balance >= cashTreeLimit && local.tp_pig_level < 1)
        local.tp_pig_levelName: 1,
    };
  }

  static Future<void> _commitClaim(
    SharedPreferences preferences,
    Map<String, Object> changes,
  ) async {
    if (!await preferences.setString(_pendingClaimKey, jsonEncode(changes))) {
      throw StateError('Unable to record the home reward claim');
    }
    await restorePendingClaim(preferences);
  }

  static Future<void> restorePendingClaim(SharedPreferences preferences) async {
    final pending = preferences.getString(_pendingClaimKey);
    if (pending == null) return;
    final changes = (jsonDecode(pending) as Map<String, dynamic>)
        .cast<String, Object>();
    await _saveReward(preferences, changes);
    if (!await preferences.remove(_pendingClaimKey)) {
      throw StateError('Unable to clear the home reward claim');
    }
  }

  static Future<void> _saveReward(
    SharedPreferences preferences,
    Map<String, Object> changes,
  ) async {
    for (final entry in changes.entries) {
      final saved = await switch (entry.value) {
        final int value => preferences.setInt(entry.key, value),
        final double value => preferences.setDouble(entry.key, value),
        final List value => preferences.setStringList(
          entry.key,
          value.cast<String>(),
        ),
        _ => throw StateError('Invalid stored home reward value'),
      };
      if (!saved) throw StateError('Unable to save the home reward');
    }
    final local = TPLocalProvider.instance;
    local.restoreDollarBalance(preferences);
    local.restoreTreeLevel(preferences);
  }

  static double _round(double value) => (value * 100).round() / 100;
}
