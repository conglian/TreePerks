import 'dart:async';

import 'package:fl_toast/fl_toast.dart' as fl_toast;
import 'package:flutter/material.dart';

import '../TPMainVC/TPHomeTree.dart';
import '../TPTool/TPAdManger.dart';
import '../TPTool/TPFonts.dart';
import '../TPTool/TPHomeProgress.dart';
import '../TPTool/TPLocalProvider.dart';
import '../TPTool/TPLogger.dart';
import '../TPTool/TPPaymentConfig.dart';
import '../TPTool/TPRankData.dart';
import 'TPAccountDialogs.dart';
import 'TPCashDialogs.dart';
import 'TPDiceDialogs.dart';
import 'TPEventDialogs.dart';
import 'TPQuizDialogs.dart';
import 'TPRewardDialogs.dart';

enum TPExitRetentionAction { exit, keepPlaying }

enum _TPRewardDialogSource { apple, diceTile, quiz }

typedef _TPAdOutcome = ({bool closed, TPAccountDialogKind? problem});

/// 各组弹窗的展示入口，调用方指定初始状态。
class TPDialogs {
  const TPDialogs._();

  static Future<void> showToast(BuildContext context, String message) =>
      fl_toast.showToast(
        context: context,
        duration: const Duration(milliseconds: 2500),
        animationBuilder: (_, animation, child) => IgnorePointer(
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: SafeArea(
          minimum: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          child: Semantics(
            liveRegion: true,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: TPFonts.family,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      );

  static Future<void> showAccount(
    BuildContext context,
    TPAccountDialogKind kind,
  ) => _show(
    context,
    kind,
    (kind, close, _) => TPAccountDialog(kind: kind, onClose: close),
    scrim: (kind) => kind == TPAccountDialogKind.rankedApple
        ? const Color(0xD9000000)
        : const Color(0xBF000000),
  );

  static Future<bool?> showInsufficientWithdrawal(BuildContext context) =>
      showAccountNoticeAction(
        context,
        TPAccountDialogKind.insufficientWithdrawal,
      );

  /// 返回是否点击了主按钮，关闭按钮和系统返回只收起弹窗。
  static Future<bool?> showAccountNoticeAction(
    BuildContext context,
    TPAccountDialogKind kind,
  ) => _present<bool>(context, (dialogContext) {
    void close([bool? action]) {
      if (ModalRoute.isCurrentOf(dialogContext) == true) {
        Navigator.of(dialogContext).pop(action);
      }
    }

    return Material(
      type: MaterialType.transparency,
      child: TPAccountDialog(
        kind: kind,
        onClose: close,
        onPrimary: () => close(true),
      ),
    );
  }, barrierColor: const Color(0xBF000000));

  /// 激励广告失败时提示具体原因，用户选择重试后保留原奖励请求。
  static Future<bool> playRewardAd(
    BuildContext context, {
    VoidCallback? onAdLimit,
  }) async {
    final outcome = await _watchAd(context, TPPigAds.rewardedPlacementId);
    if (!context.mounted) return outcome.closed;
    return _finishRewardAd(context, outcome, onAdLimit: onAdLimit);
  }

  /// 保留排行榜弹窗至广告关闭，收到关闭回调后返回可发奖的结果。
  static Future<bool?> showRankDetails(
    BuildContext context, {
    required TPUserData player,
    required List<double> bulletinAmounts,
    required double rewardDollars,
    VoidCallback? onAdLimit,
  }) async {
    var watchingAd = false;
    final outcome = await _present<_TPAdOutcome>(
      context,
      (dialogContext) => StatefulBuilder(
        builder: (context, setState) => PopScope<_TPAdOutcome>(
          canPop: !watchingAd,
          child: Material(
            type: MaterialType.transparency,
            child: TPRankedPlayerDialog(
              player: player,
              bulletinAmounts: bulletinAmounts,
              rewardDollars: rewardDollars,
              watchingAd: watchingAd,
              onPressed: () async {
                if (watchingAd ||
                    ModalRoute.isCurrentOf(dialogContext) != true) {
                  return;
                }
                setState(() => watchingAd = true);
                final result = await _watchAd(
                  dialogContext,
                  TPPigAds.rewardedPlacementId,
                );
                if (dialogContext.mounted &&
                    ModalRoute.isCurrentOf(dialogContext) == true) {
                  Navigator.of(dialogContext).pop(result);
                }
              },
            ),
          ),
        ),
      ),
      barrierDismissible: true,
      barrierColor: const Color(0xD9000000),
    );
    if (outcome == null || !context.mounted) return outcome?.closed;
    return _finishRewardAd(context, outcome, onAdLimit: onAdLimit);
  }

  static Future<void> showDice(BuildContext context, TPDiceDialogKind kind) =>
      _show(
        context,
        kind,
        (kind, close, next) =>
            TPDiceDialog(kind: kind, onClose: close, onNext: next),
        background: (kind) =>
            kind == TPDiceDialogKind.notEnoughDice ? null : _wheelBackdrop,
      );

  /// The confirmation opens Quiz so the player can earn another throw.
  static Future<bool?> showDiceUnavailable(
    BuildContext context, {
    required TPDiceWheelAnchor wheelAnchor,
  }) => _present<bool>(
    context,
    (context) => Material(
      type: MaterialType.transparency,
      child: TPDiceDialog(
        kind: TPDiceDialogKind.notEnoughDice,
        onClose: () => Navigator.of(context).pop(),
        onNext: (_) => Navigator.of(context).pop(true),
        wheelAnchor: wheelAnchor,
      ),
    ),
    barrierDismissible: true,
    barrierColor: const Color(0xBF000000),
  );

  /// Owns the full reveal interval before the live wheel starts expanding.
  static Future<bool?> showFirstDiceWheel(
    BuildContext context, {
    required Widget wheel,
  }) => showGeneralDialog<bool>(
    context: context,
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => _TPFirstDiceWheelRoute(wheel: wheel),
  );

  /// Only a rewarded ad's close event approves the landed tile's prize.
  static Future<bool?> showDiceTileReward(
    BuildContext context, {
    required TPHomeStage stage,
    required double prize,
  }) => _showRewardDialog(
    context,
    stage: stage,
    amount: prize,
    requiresAd: true,
    source: _TPRewardDialogSource.diceTile,
  );

  /// 先在同一张苹果弹窗里展示奖励，再等待激励广告关闭。
  static Future<bool?> showAppleRewardOffer(
    BuildContext context, {
    required TPHomeStage stage,
    required double amount,
    VoidCallback? onAdLimit,
    ({Widget card, Rect? bounds})? appleBalance,
  }) => _showRewardDialog(
    context,
    stage: stage,
    amount: amount,
    requiresAd: true,
    onAdLimit: onAdLimit,
    appleBalance: appleBalance,
  );

  static Future<bool?> _showRewardDialog(
    BuildContext context, {
    required TPHomeStage stage,
    required double amount,
    required bool requiresAd,
    _TPRewardDialogSource source = _TPRewardDialogSource.apple,
    bool requireClaim = false,
    VoidCallback? onAdLimit,
    ({Widget card, Rect? bounds})? appleBalance,
  }) async {
    assert(source != _TPRewardDialogSource.apple || stage.isApple);
    var watchingAd = false;
    final collected = TPLocalProvider.instance.tp_pig_level_index;
    final playsCappedAward =
        source != _TPRewardDialogSource.quiz &&
        requiresAd &&
        TPHomeProgress.isRedAppleAtCap(stage);
    final interstitialOnBack =
        !requireClaim && source != _TPRewardDialogSource.apple;
    final outcome = await _present<_TPAdOutcome>(
      context,
      (dialogContext) => StatefulBuilder(
        builder: (context, setState) {
          Future<void> settle({required bool claim}) async {
            if (watchingAd || ModalRoute.isCurrentOf(dialogContext) != true) {
              return;
            }
            if (claim && !requiresAd) {
              Navigator.of(dialogContext).pop((closed: true, problem: null));
              return;
            }
            setState(() => watchingAd = true);
            final result = await _watchAd(
              dialogContext,
              claim
                  ? TPPigAds.rewardedPlacementId
                  : TPPigAds.interstitialPlacementId,
              reportProblem: claim,
            );
            if (dialogContext.mounted &&
                ModalRoute.isCurrentOf(dialogContext) == true) {
              Navigator.of(
                dialogContext,
              ).pop(claim ? result : (closed: false, problem: null));
            }
          }

          void claim() => unawaited(settle(claim: true));
          void close() => unawaited(settle(claim: false));

          return PopScope<_TPAdOutcome>(
            canPop: !requireClaim && !interstitialOnBack && !watchingAd,
            onPopInvokedWithResult: interstitialOnBack
                ? (didPop, _) {
                    if (!didPop) close();
                  }
                : null,
            child: Material(
              type: MaterialType.transparency,
              child: IgnorePointer(
                ignoring: watchingAd,
                child: switch (source) {
                  _TPRewardDialogSource.quiz => TPQuizDialog(
                    kind: TPQuizDialogKind.rewards,
                    rewardAmount: amount,
                    rewardStage: stage,
                    requiresAd: requiresAd,
                    showCloseButton: !requireClaim,
                    onClaim: claim,
                    onClose: close,
                  ),
                  _ when stage.isApple => TPAppleRewardDialog(
                    stage: stage,
                    amount: amount,
                    collected: collected,
                    requiresAd: requiresAd,
                    onContinue: claim,
                    onClose: close,
                  ),
                  _ => TPDiceTileReward(
                    reward: (stage: stage, prize: amount),
                    onPressed: claim,
                    onClose: close,
                  ),
                },
              ),
            ),
          );
        },
      ),
      barrierColor: source == _TPRewardDialogSource.apple
          ? const Color(0xD9000000)
          : const Color(0xBF000000),
    );
    if (outcome == null || !context.mounted) return outcome?.closed;
    final approved = await _finishRewardAd(
      context,
      outcome,
      onAdLimit: onAdLimit,
    );
    if (approved && playsCappedAward && context.mounted) {
      await _showCappedAppleEarnings(context, amount, appleBalance);
    }
    return approved;
  }

  static Future<void> _showCappedAppleEarnings(
    BuildContext context,
    double amount,
    ({Widget card, Rect? bounds})? appleBalance,
  ) => _showEarningsAnimation(
    context,
    stage: TPHomeStage.redApple,
    amount: amount,
    paymentIndex: TPLocalProvider.instance.tp_account_seled_index,
    balanceCard: appleBalance?.card,
    balanceBounds: appleBalance?.bounds,
    tree: TPHomeTree.poster(TPHomeStage.redApple),
    cappedAppleCount: TPHomeProgress.redAppleGoal,
  );

  static Future<_TPAdOutcome> _watchAd(
    BuildContext context,
    String placement, {
    bool reportProblem = true,
  }) async {
    final outcome = Completer<_TPAdOutcome>();
    TPAccountDialogKind? problem;
    void complete(bool closed) {
      if (!outcome.isCompleted) {
        outcome.complete((closed: closed, problem: closed ? null : problem));
      }
    }

    try {
      await TPPigAds().tp_showAd(
        context,
        placement,
        showDialog: false,
        onProblem: reportProblem ? (kind) => problem = kind : null,
        onCacheResponse: (available) {
          if (!available) complete(false);
        },
        adDidClosed: complete,
      );
    } catch (error) {
      ASLogger.instance.warning('Unable to show ad at $placement: $error');
      if (reportProblem) problem ??= TPAccountDialogKind.adUnavailable;
      complete(false);
    }
    return outcome.future;
  }

  static Future<bool> _finishRewardAd(
    BuildContext context,
    _TPAdOutcome outcome, {
    VoidCallback? onAdLimit,
  }) async {
    while (outcome.problem != null) {
      final problem = outcome.problem!;
      if (!context.mounted || ModalRoute.isCurrentOf(context) != true) {
        return false;
      }
      final selected = await TPPigAds().showProblem(context, problem);
      if (selected != true || !context.mounted) return false;
      if (problem == TPAccountDialogKind.adLimit) {
        onAdLimit?.call();
        return false;
      }
      outcome = await _watchAd(context, TPPigAds.rewardedPlacementId);
    }
    return outcome.closed;
  }

  static Future<void> showFirstCheckIn(
    BuildContext context, {
    required Future<bool> Function() onClaim,
  }) => showDailyCheckIn(context, day: 1, completedDays: 0, onClaim: onClaim);

  static Future<void> showDailyCheckIn(
    BuildContext context, {
    required int day,
    required int completedDays,
    required Future<bool> Function() onClaim,
  }) => _show(
    context,
    TPDiceDialogKind.dailyCheckIn,
    (kind, close, _) => TPDiceDialog(
      kind: kind,
      onClose: close,
      checkInDay: day,
      completedCheckInDays: completedDays,
      onClaimCheckIn: () async {
        if (completedDays == day) {
          close();
          return;
        }
        if (await onClaim()) close();
      },
    ),
  );

  static Future<void> showHomeReward(
    BuildContext context, {
    required String label,
    String? appleAsset,
    Future<bool> Function()? onClaim,
  }) => _show(
    context,
    TPRewardDialogKind.rankClaimOpened,
    (kind, close, _) => TPRewardDialog(
      kind: kind,
      onClose: () async {
        if (onClaim == null || await onClaim()) close();
      },
      homeRewardLabel: label,
      homeRewardApple: appleAsset,
      homeRewardRequiresAd: onClaim != null,
    ),
  );

  /// 展示已结算的奖励。可让直接领取的入口跳过苹果确认弹窗。
  static Future<void> showHomeEarnings(
    BuildContext context, {
    required TPHomeStage stage,
    required double amount,
    required int paymentIndex,
    required Widget balanceCard,
    Rect? balanceBounds,
    required Widget tree,
    bool rewardAdCompleted = false,
    bool directAnimation = false,
  }) {
    if (stage.isApple && !directAnimation) {
      return showAppleReward(
        context,
        stage: stage,
        amount: amount,
        rewardAdCompleted: rewardAdCompleted,
        appleBalance: (card: balanceCard, bounds: balanceBounds),
      );
    }
    return _showEarningsAnimation(
      context,
      stage: stage,
      amount: amount,
      paymentIndex: paymentIndex,
      balanceCard: balanceCard,
      balanceBounds: balanceBounds,
      tree: tree,
    );
  }

  static Future<void> _showEarningsAnimation(
    BuildContext context, {
    required TPHomeStage stage,
    required double amount,
    required int paymentIndex,
    Widget? balanceCard,
    Rect? balanceBounds,
    required Widget tree,
    int? cappedAppleCount,
  }) => _show(
    context,
    TPPaymentConfig.paymentIndex(paymentIndex) == 1
        ? TPRewardDialogKind.moneyAwardAlternate
        : TPRewardDialogKind.moneyAward,
    (kind, close, _) => TPEarningsAnimation(
      cashApp: kind == TPRewardDialogKind.moneyAwardAlternate,
      balanceCard: balanceCard,
      balanceBounds: balanceBounds,
      tree: tree,
      rewardLabel: TPHomeProgress.rewardLabel(stage, amount),
      appleAsset: TPHomeProgress.appleAsset(stage),
      cappedAppleCount: cappedAppleCount,
      onCompleted: close,
    ),
  );

  /// 本次奖励和结算后的实收总量分别显示，集满时进度保持在阶段上限。
  static Future<void> showAppleReward(
    BuildContext context, {
    required TPHomeStage stage,
    required double amount,
    bool rewardAdCompleted = false,
    ({Widget card, Rect? bounds})? appleBalance,
  }) async {
    await _showRewardDialog(
      context,
      stage: stage,
      amount: amount,
      requiresAd: !rewardAdCompleted && TPHomeProgress.isRedAppleAtCap(stage),
      appleBalance: appleBalance,
    );
  }

  static Future<void> showQuiz(BuildContext context, TPQuizDialogKind kind) =>
      _show(
        context,
        kind,
        (kind, close, next) =>
            TPQuizDialog(kind: kind, onClose: close, onNext: next),
        scrim: (kind) => switch (kind) {
          TPQuizDialogKind.continueQuiz => Colors.transparent,
          TPQuizDialogKind.bonusTip => const Color(0xCC000000),
          _ => const Color(0xBF000000),
        },
      );

  /// 普通答题在激励广告关闭后发奖，引导答题直接发奖。
  static Future<bool?> showQuizAnswerReward(
    BuildContext context, {
    required TPHomeStage stage,
    required double? amount,
    bool requireClaim = false,
  }) => _showRewardDialog(
    context,
    stage: stage,
    amount: amount ?? 0,
    requiresAd: !requireClaim && (amount ?? 0) > 0,
    source: _TPRewardDialogSource.quiz,
    requireClaim: requireClaim,
  );

  static Future<void> showEvent(BuildContext context, TPEventDialogKind kind) =>
      _show(
        context,
        kind,
        (kind, close, next) =>
            TPEventDialog(kind: kind, onClose: close, onNext: next),
        scrim: (kind) => switch (kind) {
          TPEventDialogKind.almostThere ||
          TPEventDialogKind.almostThereAlternate ||
          TPEventDialogKind.redAppleMilestone ||
          TPEventDialogKind.goldenAppleMilestone ||
          TPEventDialogKind.leaderboardEarnings => const Color(0xD9000000),
          _ => const Color(0xBF000000),
        },
      );

  /// 余额达标时先展示运营横幅，再引导还未登记收款信息的用户。
  static Future<void> showWithdrawalMilestone(
    BuildContext context, {
    required double balance,
    required int paymentIndex,
    required bool Function() hasPaymentInformation,
  }) => _show(context, TPEventDialogKind.firstWithdrawal, (kind, close, next) {
    final dialog = TPEventDialog(
      kind: kind,
      earnings: balance,
      initialPaymentMethod: TPEventPaymentMethod
          .values[TPPaymentConfig.paymentIndex(paymentIndex)],
      onClose: close,
      onNext: next,
      onPaymentSubmit: (method, account) async {
        final saved = await TPLocalProvider.instance.savePaymentInformation(
          method.index,
          account,
        );
        if (saved) close();
        return saved;
      },
    );
    return switch (kind) {
      TPEventDialogKind.firstWithdrawal => _TPWithdrawalTimedStage(
        duration: const Duration(seconds: 2),
        onElapsed: () {
          if (hasPaymentInformation()) {
            close();
          } else {
            next(TPEventDialogKind.withdrawalEncouragement);
          }
        },
        child: IgnorePointer(child: dialog),
      ),
      TPEventDialogKind.withdrawalEncouragement => _TPWithdrawalTimedStage(
        duration: const Duration(milliseconds: 1800),
        onElapsed: () => next(TPEventDialogKind.secureWinnings),
        child: dialog,
      ),
      _ => dialog,
    };
  });

  static Future<void> showReward(
    BuildContext context,
    TPRewardDialogKind kind,
  ) => _show(
    context,
    kind,
    (kind, close, next) =>
        TPRewardDialog(kind: kind, onClose: close, onNext: next),
    background: (kind) =>
        kind == TPRewardDialogKind.wheelExit ? _wheelBackdrop : null,
    contentKey: (kind) => kind == TPRewardDialogKind.flipCardOpened
        ? TPRewardDialogKind.flipCard
        : kind,
  );

  /// 展示退出挽留弹窗，返回键关闭时不选择任何按钮。
  static Future<TPExitRetentionAction?> showExitRetention(
    BuildContext context,
  ) => _present(context, (context) {
    void choose(TPExitRetentionAction action) {
      if (ModalRoute.isCurrentOf(context) == true) {
        Navigator.of(context).pop(action);
      }
    }

    return _TPDialogFlow(
      initialKind: TPRewardDialogKind.wheelExit,
      background: (_) => _wheelBackdrop,
      builder: (_, _, _) => TPExitRetentionDialog(
        onExit: () => choose(TPExitRetentionAction.exit),
        onKeepPlaying: () => choose(TPExitRetentionAction.keepPlaying),
      ),
    );
  });

  static Future<void> showCash(BuildContext context, TPCashDialogKind kind) =>
      _show(
        context,
        kind,
        (kind, close, next) =>
            TPCashDialog(kind: kind, onClose: close, onNext: next),
        scrim: (kind) => switch (kind) {
          TPCashDialogKind.withdrawalReceipt ||
          TPCashDialogKind.payoutAccountVerification => const Color(0xD9000000),
          _ => const Color(0xBF000000),
        },
        contentKey: (kind) => kind == TPCashDialogKind.applicationQueued
            ? TPCashDialogKind.applicationProgress
            : kind,
      );

  static const _wheelBackdrop = IgnorePointer(
    child: ExcludeSemantics(child: TPDiceWheelBackdrop()),
  );

  static Future<void> _show<T extends Enum>(
    BuildContext context,
    T kind,
    _TPDialogBuilder<T> builder, {
    Color Function(T kind)? scrim,
    Widget? Function(T kind)? background,
    T Function(T kind)? contentKey,
  }) => _present<void>(
    context,
    (_) => _TPDialogFlow<T>(
      initialKind: kind,
      builder: builder,
      scrim: scrim,
      background: background,
      contentKey: contentKey,
    ),
  );

  static Future<T?> _present<T>(
    BuildContext context,
    WidgetBuilder builder, {
    bool barrierDismissible = false,
    Color barrierColor = Colors.transparent,
  }) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return showGeneralDialog<T>(
      context: context,
      transitionDuration: duration,
      barrierColor: barrierColor,
      barrierDismissible: barrierDismissible,
      barrierLabel: barrierDismissible
          ? MaterialLocalizations.of(context).modalBarrierDismissLabel
          : null,
      pageBuilder: (context, _, _) => builder(context),
    );
  }
}

class _TPWithdrawalTimedStage extends StatefulWidget {
  const _TPWithdrawalTimedStage({
    required this.duration,
    required this.onElapsed,
    required this.child,
  });

  final Duration duration;
  final VoidCallback onElapsed;
  final Widget child;

  @override
  State<_TPWithdrawalTimedStage> createState() =>
      _TPWithdrawalTimedStageState();
}

class _TPWithdrawalTimedStageState extends State<_TPWithdrawalTimedStage> {
  Timer? _timer;
  bool _finished = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) != true) {
      _timer?.cancel();
      _timer = null;
    } else if (!_finished) {
      _timer ??= Timer(widget.duration, () {
        _timer = null;
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          _finished = true;
          widget.onElapsed();
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _TPFirstDiceWheelRoute extends StatefulWidget {
  const _TPFirstDiceWheelRoute({required this.wheel});

  final Widget wheel;

  @override
  State<_TPFirstDiceWheelRoute> createState() => _TPFirstDiceWheelRouteState();
}

class _TPFirstDiceWheelRouteState extends State<_TPFirstDiceWheelRoute> {
  late final Timer _dismissTimer;

  @override
  void initState() {
    super.initState();
    _dismissTimer = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context).removeRoute(route, true);
      }
    });
  }

  @override
  void dispose() {
    _dismissTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Material(
      type: MaterialType.transparency,
      child: TPDiceFirstWheelCelebration(wheel: widget.wheel),
    ),
  );
}

typedef _TPDialogBuilder<T extends Enum> =
    Widget Function(T kind, VoidCallback close, ValueChanged<T> next);

class _TPDialogFlow<T extends Enum> extends StatefulWidget {
  const _TPDialogFlow({
    required this.initialKind,
    required this.builder,
    this.scrim,
    this.background,
    this.contentKey,
  });

  final T initialKind;
  final _TPDialogBuilder<T> builder;
  final Color Function(T kind)? scrim;
  final Widget? Function(T kind)? background;
  final T Function(T kind)? contentKey;

  @override
  State<_TPDialogFlow<T>> createState() => _TPDialogFlowState<T>();
}

class _TPDialogFlowState<T extends Enum> extends State<_TPDialogFlow<T>> {
  late T _kind = widget.initialKind;

  void _close() {
    if (mounted && ModalRoute.isCurrentOf(context) == true) {
      Navigator.of(context).pop();
    }
  }

  void _next(T kind) {
    if (_kind != kind && ModalRoute.isCurrentOf(context) == true) {
      setState(() => _kind = kind);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ?widget.background?.call(_kind),
          ColoredBox(
            color: widget.scrim?.call(_kind) ?? const Color(0xBF000000),
          ),
          AnimatedSwitcher(
            duration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 210),
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [
                for (final child in previous)
                  IgnorePointer(child: ExcludeSemantics(child: child)),
                ?current,
              ],
            ),
            child: KeyedSubtree(
              key: ValueKey(widget.contentKey?.call(_kind) ?? _kind),
              child: widget.builder(_kind, _close, _next),
            ),
          ),
        ],
      ),
    );
  }
}
