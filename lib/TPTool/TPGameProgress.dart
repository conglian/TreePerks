import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../TPModel/TPNumberModel.dart';

typedef _PrizeRange = ({num minimum, num maximum});

/// TreePerks 的游戏进程配置，从应用内的 game_progress.json 读取。
class TPGameProgress {
  static const asset = 'assets/File/game_progress.json';
  static const defaultBirdChestCount = 3;
  static final _random = Random();
  static TPGameProgress? _cached;

  TPGameProgress._({
    required this._interstitial,
    required this._money,
    required this._redApple,
    required this._goldApple,
    required this._cutIn,
    required this._queueStart,
    required this.firstAdPrize,
    required this.firstApplePrize,
    required this.firstGoldPrize,
    required this.notificationPrize,
    required this.wheelSymbolCount,
    required this.bubbleInterval,
    required this.birdInterval,
    required this.birdChestCount,
    required this.withdrawalTasks,
  });

  final List<_ProgressTier<int>> _interstitial;
  final List<_ProgressTier<_PrizeRange>> _money;
  final List<_ProgressTier<_PrizeRange>> _redApple;
  final List<_ProgressTier<_PrizeRange>> _goldApple;
  final List<_ProgressTier<_PrizeRange>> _cutIn;
  final _PrizeRange _queueStart;

  /// 完成新手流程中的首次激励广告后发放的美元奖励。
  final double firstAdPrize;

  /// 首次发放红苹果时使用的固定数量。
  final double firstApplePrize;

  /// 首次发放金苹果时使用的固定数量。
  final double firstGoldPrize;

  /// 通过二次通知引导开启通知权限后发放的美元奖励。
  final double notificationPrize;

  /// 满足转盘解锁条件所需累计命中的特殊图标数。
  final int wheelSymbolCount;

  /// 首页奖励气泡的刷新间隔，JSON 的单位为秒。
  final Duration bubbleInterval;

  /// 首页金鸟的刷新间隔，JSON 的单位为秒。
  final Duration birdInterval;

  /// 解锁首页金鸟宝箱需收集的金鸟数。
  final int birdChestCount;

  /// 提现任务列表，每项包含任务标识和目标数量。
  final List<TPTixianTask> withdrawalTasks;

  /// 加载并缓存打包在应用内的配置。可离线调用。
  static Future<TPGameProgress> load() async {
    final cached = _cached;
    if (cached != null) return cached;

    final source = await rootBundle.loadString(asset);
    return _cached ??= TPGameProgress.fromJson(
      jsonDecode(source) as Map<String, dynamic>,
    );
  }

  /// 从游戏进程 JSON 解析配置，保留区间端点的小数与空上限。
  factory TPGameProgress.fromJson(
    Map<String, dynamic> json,
  ) => TPGameProgress._(
    interstitial: _readTiers(json, 'int_ad', (tier) {
      final point = tier['point'] as int;
      if (point < 0 || point > 100) {
        throw const FormatException('int_ad.point must be between 0 and 100');
      }
      return point;
    }),
    money: _readTiers(json, 'money_prize', (tier) => _readPrize(tier['prize'])),
    redApple: _readTiers(
      json,
      'apple_prize',
      (tier) => _readPrize(tier['prize']),
    ),
    goldApple: _readTiers(
      json,
      'gold_prize',
      (tier) => _readPrize(tier['prize']),
    ),
    cutIn: _readTiers(json, 'cut_in', (tier) => _readPrize(tier['prize'])),
    queueStart: _readPrize(json['queue_first_point']),
    firstAdPrize: (json['first_ad_prize'] as num).toDouble(),
    firstApplePrize: (json['first_apple_prize'] as num).toDouble(),
    firstGoldPrize: (json['first_gold_prize'] as num).toDouble(),
    notificationPrize: (json['notification_prize'] as num).toDouble(),
    wheelSymbolCount: json['wheel_symbol_count'] as int,
    bubbleInterval: Duration(seconds: json['bubble_interval'] as int),
    birdInterval: Duration(seconds: json['bird_interval'] as int),
    birdChestCount: switch (json['bird_chest_count']) {
      final int count when count > 0 => count,
      _ => defaultBirdChestCount,
    },
    withdrawalTasks: List.unmodifiable(
      (json['tixian_task'] as List).map(
        (task) => TPTixianTask.fromJson(task as Map<String, dynamic>),
      ),
    ),
  );

  /// 返回当前美元余额对应的插屏概率（0–100）。有上限的区间在交界点取前一档，
  /// `99–null` 匹配严格大于 99 的余额。没有对应区间时返回 0。
  int interstitialProbability(num dollarBalance) {
    for (final tier in _interstitial) {
      final end = tier.end;
      final matches = end == null
          ? dollarBalance > tier.first
          : dollarBalance >= tier.first && dollarBalance <= end;
      if (matches) return tier.value;
    }
    return 0;
  }

  /// 按当前美元余额随机判断是否展示插屏。概率 80 表示 100 次中期望命中 80 次。
  bool shouldShowInterstitial(num dollarBalance, {Random? random}) =>
      (random ?? _random).nextInt(100) < interstitialProbability(dollarBalance);

  /// 按当前美元余额取得精确到分的随机奖励。首页可用下一档填补配置缺档。
  double? moneyPrize(
    num dollarBalance, {
    Random? random,
    bool useNextTierInGaps = false,
  }) => _samplePrize(
    _money,
    dollarBalance,
    random ?? _random,
    useNextTierInGaps: useNextTierInGaps,
  );

  /// 排行榜只发美元，余额超过已配置区间时沿用最后一档。
  double? rankMoneyPrize(num dollarBalance, {Random? random}) {
    final lastEnd = _money.isEmpty ? null : _money.last.end;
    if (lastEnd != null && dollarBalance >= lastEnd) {
      return _sampleCents(_money.last.value, random ?? _random);
    }
    return moneyPrize(dollarBalance, random: random, useNextTierInGaps: true);
  }

  /// 按已收集的红苹果数量获取后续奖励，发放后最多到 10 个。
  /// 已达目标时返回 0。首页可用下一档填补配置缺档。
  double? applePrize(
    num collected, {
    Random? random,
    bool useNextTierInGaps = false,
  }) => _sampleApple(
    _redApple,
    collected,
    10,
    random ?? _random,
    useNextTierInGaps: useNextTierInGaps,
  );

  /// 按已收集的金苹果数量获取后续奖励，发放后最多到 5 个。
  /// 已达目标时返回 0。首页可用下一档填补配置缺档。
  double? goldPrize(
    num collected, {
    Random? random,
    bool useNextTierInGaps = false,
  }) => _sampleApple(
    _goldApple,
    collected,
    5,
    random ?? _random,
    useNextTierInGaps: useNextTierInGaps,
  );

  /// 骰子在苹果集满后继续按最后一档取数，实际到账按收集上限结算。
  double? lastApplePrize({required bool golden, Random? random}) {
    final tiers = golden ? _goldApple : _redApple;
    if (tiers.isEmpty) return null;
    return _sampleCents(tiers.last.value, random ?? _random);
  }

  /// 判断特殊图标累计数量是否达到转盘阈值，调用方负责实际激活时机。
  bool hasEnoughWheelSymbols(int matchedSymbols) =>
      matchedSymbols >= wheelSymbolCount;

  /// 首次进入提现排队时随机给出的起始进度，返回整数百分点。
  int queueFirstPoint({Random? random}) =>
      _sampleWhole(_queueStart, random ?? _random);

  /// 按当前名次随机计算插队前进的名次数量，最多推进到第 1 名。
  /// 传入 1 表示第一名。没有对应区间时返回 0。
  int cutInAdvance(int currentRank, {Random? random}) {
    if (currentRank <= 1) return 0;
    final range = _matchingPrize(_cutIn, currentRank, includeLastEnd: true);
    return range == null
        ? 0
        : min(currentRank - 1, _sampleWhole(range, random ?? _random));
  }

  static List<_ProgressTier<T>> _readTiers<T>(
    Map<String, dynamic> json,
    String key,
    T Function(Map<String, dynamic>) readValue,
  ) => List.unmodifiable(
    (json[key] as List).map((entry) {
      final tier = entry as Map<String, dynamic>;
      return _ProgressTier(
        tier['first_number'] as num,
        tier['end_number'] as num?,
        readValue(tier),
      );
    }),
  );

  static _PrizeRange _readPrize(Object? value) {
    if (value case [final num minimum, final num maximum]
        when minimum.isFinite &&
            maximum.isFinite &&
            minimum >= 0 &&
            maximum >= minimum) {
      return (minimum: minimum, maximum: maximum);
    }
    throw const FormatException('Expected a valid [minimum, maximum] prize');
  }

  static _PrizeRange? _matchingPrize(
    List<_ProgressTier<_PrizeRange>> tiers,
    num value, {
    bool includeLastEnd = false,
    bool useNextTierInGaps = false,
  }) {
    _ProgressTier<_PrizeRange>? next;
    var hasEarlierTier = false;
    for (final tier in tiers) {
      final end = tier.end;
      if (value >= tier.first && (end == null || value < end)) {
        return tier.value;
      }
      if (useNextTierInGaps) {
        if (end != null && value >= end) {
          hasEarlierTier = true;
        } else if (value < tier.first &&
            (next == null || tier.first < next.first)) {
          next = tier;
        }
      }
    }
    if (includeLastEnd && tiers.isNotEmpty && value == tiers.last.end) {
      return tiers.last.value;
    }
    return hasEarlierTier ? next?.value : null;
  }

  static double? _samplePrize(
    List<_ProgressTier<_PrizeRange>> tiers,
    num value,
    Random random, {
    required bool useNextTierInGaps,
  }) {
    final prize = _matchingPrize(
      tiers,
      value,
      useNextTierInGaps: useNextTierInGaps,
    );
    if (prize == null) return null;
    return _sampleCents(prize, random);
  }

  static double _sampleCents(_PrizeRange prize, Random random) {
    final minimum = (prize.minimum * 100).round();
    final maximum = (prize.maximum * 100).round();
    return (minimum + random.nextInt(maximum - minimum + 1)) / 100;
  }

  static double? _sampleApple(
    List<_ProgressTier<_PrizeRange>> tiers,
    num collected,
    int goal,
    Random random, {
    required bool useNextTierInGaps,
  }) {
    if (collected >= goal) return 0;
    final prize = _samplePrize(
      tiers,
      collected,
      random,
      useNextTierInGaps: useNextTierInGaps,
    );
    if (prize == null) return null;
    final remaining = (goal * 100 - (collected * 100).round()) / 100;
    return min(prize, remaining);
  }

  static int _sampleWhole(_PrizeRange range, Random random) {
    final minimum = range.minimum.ceil();
    final maximum = range.maximum.floor();
    return minimum + random.nextInt(maximum - minimum + 1);
  }
}

class _ProgressTier<T> {
  const _ProgressTier(this.first, this.end, this.value);

  final num first;
  final num? end;
  final T value;
}
