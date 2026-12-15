import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../TPBase/TPTabBar.dart';
import '../TPBase/TPWithdrawalMilestonePrompt.dart';
import '../TPDialog/TPDialogs.dart';
import '../TPMainVC/TPCashPage.dart';
import '../TPMainVC/TPDicePage.dart';
import '../TPMainVC/TPHomePage.dart';
import '../TPMainVC/TPQuizPage.dart';
import '../TPTool/TPAdManger.dart';
import '../TPTool/TPGameProgress.dart';
import '../TPTool/TPImg.dart';
import '../TPTool/TPLogger.dart';
import 'TPOnboardingAdvertiserStep.dart';
import 'TPOnboardingManager.dart';
import 'TPOnboardingSteps01To05.dart';
import 'TPOnboardingSteps06To10.dart';
import 'TPOnboardingWidgets.dart';
import 'TPOnboardingWithdrawalNotice.dart';

class TPOnboardingFlow extends StatefulWidget {
  const TPOnboardingFlow({super.key, this.repeatAfterCompletion = true});

  final bool repeatAfterCompletion;

  @override
  State<TPOnboardingFlow> createState() => _TPOnboardingFlowState();
}

class _TPOnboardingFlowState extends State<TPOnboardingFlow> {
  late final _manager = TPOnboardingManager(
    repeatAfterCompletion: widget.repeatAfterCompletion,
  );
  final _diceWheelReveal = ValueNotifier<double>(0);
  TPTab _completedTab = TPTab.tree;
  double? _firstAdPrize;
  Timer? _stepTimer;
  int? _observedStep;
  bool _guidedQuizFinished = false;
  bool _requestingFirstAd = false;
  bool _autoCheckIn = false;

  @override
  void initState() {
    super.initState();
    _manager.addListener(_onStepChanged);
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      _firstAdPrize = (await TPGameProgress.load()).firstAdPrize;
    } catch (error) {
      ASLogger.instance.warning('Unable to load the first ad reward: $error');
    }
    if (!mounted) return;
    await _manager.restore();
    if (mounted && _manager.isCompleted && _manager.currentStep == null) {
      _startDailyCheckIn();
    }
  }

  void _onStepChanged() {
    final step = _manager.currentStep;
    if (step == _observedStep) return;
    _observedStep = step;
    _stepTimer?.cancel();
    if (step == 7) {
      _stepTimer = Timer(
        const Duration(seconds: 5),
        () => unawaited(_advance(7)),
      );
    }
    if (step == TPOnboardingManager.advertiserStep ||
        step == TPOnboardingManager.lastStep) {
      _guidedQuizFinished = true;
    }
  }

  Future<void> _claimIntroQuizPrize() async {
    await _manager.claimQuizPrize();
    if (mounted && _manager.isQuizPrizeClaimed) {
      await _advance(TPOnboardingManager.quizSettlementStep);
    }
  }

  Future<void> _advance(int step) async {
    final moved = await _manager.advance(step);
    if (mounted && moved && step == TPOnboardingManager.lastStep) {
      setState(() {
        _completedTab = TPTab.quiz;
        _autoCheckIn = true;
      });
    }
  }

  Future<void> _playFirstRewardAd() async {
    if (_requestingFirstAd ||
        _manager.currentStep != TPOnboardingManager.firstAdStep) {
      return;
    }
    _requestingFirstAd = true;
    try {
      final prize = _firstAdPrize ?? (await TPGameProgress.load()).firstAdPrize;
      if (!mounted) return;
      _firstAdPrize = prize;
      final result = Completer<bool>();
      void finish(bool closed) {
        if (!result.isCompleted) result.complete(closed);
      }

      unawaited(
        TPPigAds()
            .tp_showAd(
              context,
              TPPigAds.rewardedPlacementId,
              showDialog: false,
              onCacheResponse: (available) {
                if (!available) finish(false);
              },
              adDidClosed: finish,
            )
            .catchError((Object error) {
              ASLogger.instance.warning(
                'Unable to play the first rewarded ad: $error',
              );
              finish(false);
            }),
      );
      final closed = await result.future;
      if (!mounted) return;
      if (closed) {
        await _manager.advance(
          TPOnboardingManager.firstAdStep,
          firstAdPrize: prize,
        );
      } else {
        await _handleFirstAdFailure();
      }
    } catch (error) {
      ASLogger.instance.warning(
        'Unable to prepare the first rewarded ad: $error',
      );
      if (mounted) await _handleFirstAdFailure();
    } finally {
      _requestingFirstAd = false;
    }
  }

  Future<void> _handleFirstAdFailure() async {
    await _manager.recordFirstAdFailure();
    if (mounted && !_manager.canSkipFirstAd) {
      unawaited(TPDialogs.showToast(context, 'Ad unavailable. Try again.'));
    }
  }

  void _startDailyCheckIn() {
    if (!_manager.shouldShowFirstCheckIn) {
      setState(() => _autoCheckIn = true);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await TPDialogs.showFirstCheckIn(
        context,
        onClaim: _manager.claimFirstCheckIn,
      );
      if (mounted) {
        await _manager.dismissFirstCheckIn();
        if (mounted) setState(() => _autoCheckIn = true);
      }
    });
  }

  @override
  void dispose() {
    _stepTimer?.cancel();
    _diceWheelReveal.dispose();
    _manager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _manager,
      builder: (context, child) {
        final step = _manager.currentStep;
        final isGuide = step != null && step >= 5;
        final showMainTabs = _manager.isCompleted;
        final continuingQuiz = _completedTab == TPTab.quiz;
        return TPWithdrawalMilestonePrompt(
          enabled:
              showMainTabs &&
              (continuingQuiz || !_manager.shouldShowFirstCheckIn),
          deferUntilBalanceChanges: continuingQuiz,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (isGuide || showMainTabs) _buildMainTabs(step),
              if (step != null && isGuide)
                TPOnboardingGuideMask(
                  step: step,
                  onNext: () {
                    if (step == TPOnboardingManager.firstAdStep) {
                      unawaited(_playFirstRewardAd());
                    } else {
                      unawaited(_advance(step));
                    }
                  },
                ),
              if (!showMainTabs)
                _buildOverlay(
                  step,
                  isGuide: isGuide,
                  reduceMotion: reduceMotion,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMainTabs(int? step) => TPMainTabPage(
    key: const ValueKey('tp-onboarding-live-app'),
    enableExitRetention: step == null,
    requestedTab: switch (step) {
      TPOnboardingManager.quizStep => TPTab.quiz,
      TPOnboardingManager.lastStep => TPTab.dice,
      null => _completedTab,
      _ => TPTab.tree,
    },
    homeBuilder: (selectTab) => TPHomePage(
      onDice: () => selectTab(TPTab.dice),
      onQuiz: () => selectTab(TPTab.quiz),
      onCash: () => selectTab(TPTab.cash),
      showTree: step != 10 && step != 11,
      isOnboarding: step != null,
      autoCheckIn: _autoCheckIn,
      autoFirstCheckIn:
          _completedTab == TPTab.quiz && _manager.shouldShowFirstCheckIn,
    ),
    pageBuilders: {
      TPTab.dice: (selectTab) => TPDicePage(
        onQuiz: () => selectTab(TPTab.quiz),
        isOnboarding: step != null,
        wheelBackdrop: _diceWheelReveal,
      ),
      TPTab.quiz: (selectTab) => TPQuizPage(
        onCash: () => selectTab(TPTab.cash),
        onDice: () => selectTab(TPTab.dice),
        isOnboarding: step != null,
        earnsDice: step == null,
        initialQuestionIndex: _guidedQuizFinished
            ? TPOnboardingManager.quizQuestionCount
            : 0,
        guide: step == TPOnboardingManager.quizStep
            ? (
                questionIndex: _manager.quizQuestionIndex,
                onClaimReward: _manager.claimGuidedQuizAnswer,
              )
            : null,
      ),
      TPTab.cash: (selectTab) => TPCashPage(
        onQuiz: () => selectTab(TPTab.quiz),
        onDice: () => selectTab(TPTab.dice),
      ),
    },
    pageBackdrops: {
      TPTab.dice: TPDiceBackdrop(wheelBackdrop: _diceWheelReveal),
      TPTab.quiz: const TPQuizBackdrop(),
    },
  );

  Widget _buildOverlay(
    int? step, {
    required bool isGuide,
    required bool reduceMotion,
  }) {
    final brightness = isGuide ? Brightness.light : Brightness.dark;
    const introBackground = Color(0xFFE7F0FB);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: brightness,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: brightness,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Material(
        type: isGuide ? MaterialType.transparency : MaterialType.canvas,
        color: isGuide ? null : introBackground,
        child: TPOnboardingStage(
          key: const ValueKey('tp-onboarding-overlay'),
          backgroundColor: isGuide ? Colors.transparent : introBackground,
          edgeOverlay: switch (step) {
            8 => const TPOnboardingRewardCallouts(),
            _ => null,
          },
          backdrop: step != null && !isGuide
              ? const TPImg(
                  key: ValueKey('tp-onboarding-intro-backdrop'),
                  name: TPOnboardingSteps01To05.backdropAsset,
                  fit: BoxFit.fill,
                )
              : null,
          child: AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 350),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [
                for (final page in previous)
                  IgnorePointer(child: ExcludeSemantics(child: page)),
                ?current,
              ],
            ),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: animation.drive(
                  Tween(begin: const Offset(0, .012), end: Offset.zero),
                ),
                child: child,
              ),
            ),
            child: step == null
                ? const SizedBox.expand()
                : KeyedSubtree(
                    key: ValueKey('tp-onboarding-step-$step'),
                    child: _buildStep(step),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep(int step) {
    void next() => unawaited(_advance(step));

    if (step <= 5) {
      return TPOnboardingSteps01To05(step: step, onNext: next);
    }
    if (step <= 11) {
      return TPOnboardingSteps06To10(
        step: step,
        onNext: next,
        firstAdPrize: _manager.firstAdReward ?? _firstAdPrize,
        firstRewardDeadline: _manager.firstRewardDeadline,
        quizPrize: _manager.quizPrize,
        onClaimQuizPrize: () => unawaited(_claimIntroQuizPrize()),
        onSkipFirstAd: _manager.canSkipFirstAd
            ? () {
                if (!_requestingFirstAd) unawaited(_manager.skipFirstAd());
              }
            : null,
      );
    }
    if (step == TPOnboardingManager.advertiserStep) {
      return TPOnboardingAdvertiserStep(onNext: next);
    }
    return TPOnboardingWithdrawalNotice(
      onNext: next,
      playerCount: _manager.unlockPlayerCount,
    );
  }
}
