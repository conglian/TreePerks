import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../TPTool/TPDollarBalance.dart';
import '../TPTool/TPFonts.dart';
import '../TPTool/TPHomeProgress.dart';
import '../TPTool/TPImg.dart';
import '../TPTool/TPLocalProvider.dart';
import '../TPTool/TPPaymentConfig.dart';
import '../TPTool/TPRankData.dart';
import '../TPTool/TPResponsive.dart';
import '../TPTool/TPText.dart';
import 'TPDialogWidgets.dart';

const _tpQuizDialogArt = 'assets/image/dialog/quiz';
const _tpEventDialogArt = 'assets/image/dialog/event';
const _tpQuizCardArt = 'assets/image/quiz';

/// 第三排答题弹层的各个展示状态。
enum TPQuizDialogKind {
  /// 03 答题收益、待入账奖励和提现进度。
  rewards,

  /// 04 在答题板内提示继续答题。
  continueQuiz,

  /// 05 提示骰子可加快提现进度。
  bonusTip,

  /// 06 提示继续答题可解锁提现流程。
  withdrawalAccess,

  /// 06-1 普通苹果收集阶段。
  appleStage,

  /// 06-2 金苹果收集阶段。
  goldenAppleStage,
}

/// 独立答题弹层，负责展示奖励和传递操作。
class TPQuizDialog extends StatelessWidget {
  const TPQuizDialog({
    super.key,
    required this.kind,
    required this.onClose,
    this.onNext,
    this.onClaim,
    this.rewardAmount = 0,
    this.rewardStage,
    this.requiresAd = false,
    this.showCloseButton = false,
  });

  final TPQuizDialogKind kind;
  final VoidCallback onClose;
  final ValueChanged<TPQuizDialogKind>? onNext;
  final VoidCallback? onClaim;
  final double rewardAmount;
  final TPHomeStage? rewardStage;
  final bool requiresAd;
  final bool showCloseButton;

  VoidCallback _next(TPQuizDialogKind next) {
    final callback = onNext;
    return callback == null ? onClose : () => callback(next);
  }

  @override
  Widget build(BuildContext context) {
    return TPDialogStage(
      key: ValueKey(kind),
      children: switch (kind) {
        TPQuizDialogKind.rewards => [
          if (rewardStage case final stage?)
            Positioned(
              left: 0,
              right: 0,
              top: 77,
              height: 86,
              child: _TPQuizRewardBulletins(
                key: const ValueKey('tp-quiz-reward-bulletin'),
                stage: stage,
              ),
            ),
          Positioned(
            left: 19,
            top: 202,
            width: 338,
            height: 409,
            child: TPDialogMotion(
              effect: TPDialogEffect.celebration,
              child: _TPQuizRewards(
                onClaim: onClaim ?? _next(TPQuizDialogKind.continueQuiz),
                onClose: showCloseButton ? onClose : null,
                amount: rewardAmount,
                stage: rewardStage,
                requiresAd: requiresAd,
              ),
            ),
          ),
        ],
        TPQuizDialogKind.continueQuiz || TPQuizDialogKind.bonusTip => [
          Positioned(
            left: 33,
            top: 369,
            width: 309,
            height: 294,
            child: _TPQuizContinuePanel(
              highlighted: kind == TPQuizDialogKind.continueQuiz,
              onContinue: kind == TPQuizDialogKind.continueQuiz
                  ? _next(TPQuizDialogKind.bonusTip)
                  : _next(TPQuizDialogKind.withdrawalAccess),
            ),
          ),
          if (kind == TPQuizDialogKind.bonusTip)
            Positioned(
              left: 26,
              top: 265,
              width: 323,
              height: 121,
              child: TPDialogMotion(
                effect: TPDialogEffect.rise,
                child: _TPQuizTip(
                  arrowAtTop: true,
                  title: 'More ways to earn money Just for you.',
                  body: const TextSpan(
                    text:
                        'Use your 🎲 to unlock extra progress and reach your cashout faster.',
                  ),
                  onPressed: _next(TPQuizDialogKind.withdrawalAccess),
                ),
              ),
            ),
        ],
        TPQuizDialogKind.withdrawalAccess ||
        TPQuizDialogKind.appleStage ||
        TPQuizDialogKind.goldenAppleStage => _withdrawalStage(),
      },
    );
  }

  List<Widget> _withdrawalStage() {
    final isAccess = kind == TPQuizDialogKind.withdrawalAccess;
    final isGold = kind == TPQuizDialogKind.goldenAppleStage;
    final title = switch (kind) {
      TPQuizDialogKind.withdrawalAccess => 'Unlock Withdrawal Access',
      TPQuizDialogKind.appleStage => 'Apple Stage Unlocked!',
      _ => 'Go for Gold!',
    };
    final body = switch (kind) {
      TPQuizDialogKind.withdrawalAccess => const TextSpan(
        text:
            "Advertisers need a quick check to confirm you're real.\n\nPass 3 easy questions and move closer to cashing out!",
      ),
      TPQuizDialogKind.appleStage => const TextSpan(
        text: 'Answer quizzes to collect ',
        children: [
          TextSpan(
            text: '10',
            style: TextStyle(
              color: Color(0xFF0BFFF3),
              fontWeight: FontWeight.w900,
            ),
          ),
          TextSpan(text: ' apples and reach your '),
          TextSpan(
            text: r'$100',
            style: TextStyle(
              color: Color(0xFF95FF00),
              fontWeight: FontWeight.w900,
            ),
          ),
          TextSpan(text: ' cash-out goal.'),
        ],
      ),
      _ => const TextSpan(
        text: 'Answer quizzes to collect ',
        children: [
          TextSpan(
            text: '5',
            style: TextStyle(
              color: Color(0xFF0BFFF3),
              fontWeight: FontWeight.w900,
            ),
          ),
          TextSpan(text: ' golden apples for priority payout.'),
        ],
      ),
    };
    return [
      const Positioned(
        left: 10,
        top: 263,
        width: 356,
        height: 458,
        child: TPDialogMotion(
          effect: TPDialogEffect.rise,
          delay: Duration(milliseconds: 90),
          child: _TPQuizDialogAnswerPanel(),
        ),
      ),
      Positioned(
        left: 27,
        top: isAccess ? 103 : 133,
        width: 323,
        height: isAccess ? 153 : 123,
        child: TPDialogMotion(
          effect: TPDialogEffect.rise,
          child: _TPQuizTip(
            title: title,
            body: body,
            centeredTitle: isAccess,
            onPressed: onClose,
          ),
        ),
      ),
      if (!isAccess)
        Positioned(
          left: isGold ? 258 : 274,
          top: isGold ? 85 : 100,
          width: isGold ? 94 : 62,
          height: isGold ? 96 : 64,
          child: IgnorePointer(
            child: TPDialogMotion(
              effect: TPDialogEffect.celebration,
              delay: const Duration(milliseconds: 150),
              child: TPImg(
                name:
                    '$_tpEventDialogArt/${isGold ? 'gold_apple' : 'red_apple'}.png',
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
    ];
  }
}

/// 答题 06 的展示卡，三个弹窗状态共用题目和已揭晓的答案。
class _TPQuizDialogAnswerPanel extends StatelessWidget {
  const _TPQuizDialogAnswerPanel();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      key: ValueKey('tp-quiz-dialog-answer-panel'),
      fit: StackFit.expand,
      children: [
        TPImg(name: '$_tpQuizCardArt/tp_quiz_board.png', fit: BoxFit.contain),
        Positioned(
          left: 100,
          right: 101,
          top: 45.5,
          height: 42,
          child: TPFitText(
            span: TextSpan(
              text: 'Qiuz',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                color: Color(0xFF7E3003),
                shadows: [
                  Shadow(
                    color: Color(0xFFFFF7CD),
                    offset: Offset(0, 1),
                    blurRadius: 1.2,
                  ),
                ],
              ),
            ),
            align: TextAlign.center,
          ),
        ),
        Positioned(
          left: 27,
          top: 115,
          width: 302,
          height: 151,
          child: TPImg(
            name: '$_tpQuizCardArt/tp_quiz_question.png',
            fit: BoxFit.cover,
          ),
        ),
        Positioned(
          left: 42,
          top: 126,
          width: 278,
          height: 114,
          child: TPImg(
            name: '$_tpQuizDialogArt/tp_quiz_dialog_question_glow.png',
          ),
        ),
        Positioned(
          left: 47,
          right: 52,
          top: 161,
          height: 46,
          child: TPText(
            text: 'When can you withdraw\nyou cash?',
            size: 20,
            color: Colors.white,
            weight: FontWeight.w500,
            maxLines: 2,
          ),
        ),
        Positioned(
          left: 31,
          top: 282,
          width: 289,
          height: 50,
          child: TPQuizAnswerResult(
            letter: 'A',
            answer: 'Jupiter',
            correct: true,
            animateBadge: true,
          ),
        ),
        Positioned(
          left: 31,
          top: 342,
          width: 289,
          height: 50,
          child: TPQuizAnswerResult(
            letter: 'B',
            answer: 'Mars',
            correct: false,
            animateBadge: true,
          ),
        ),
      ],
    );
  }
}

class TPQuizAnswerResult extends StatelessWidget {
  const TPQuizAnswerResult({
    super.key,
    required this.letter,
    required this.answer,
    required this.correct,
    this.selected,
    this.animateBadge = false,
  });

  final String letter;
  final String answer;
  final bool correct;
  final bool? selected;
  final bool animateBadge;

  @override
  Widget build(BuildContext context) {
    final badge = Stack(
      fit: StackFit.expand,
      children: [
        TPImg(
          name:
              '$_tpQuizDialogArt/tp_quiz_dialog_answer_${correct ? 'correct' : 'incorrect'}.png',
        ),
        if (!correct)
          const Positioned(
            left: 8,
            top: 8,
            width: 18.58,
            height: 18.38,
            child: TPImg(
              name: '$_tpQuizDialogArt/tp_quiz_dialog_answer_cross.png',
            ),
          ),
      ],
    );
    return Semantics(
      label: '$letter, $answer, ${correct ? 'Correct' : 'Incorrect'}',
      selected: selected,
      liveRegion: selected == true,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: correct ? const Color(0xFFE6FCE0) : const Color(0xFFFCE0E0),
          border: Border.all(
            color: correct ? const Color(0xFF31ED28) : const Color(0xFFED2828),
            width: 2,
          ),
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 10,
              width: 32,
              top: 0,
              bottom: 0,
              child: TPText(
                text: letter,
                size: 20,
                color: correct
                    ? const Color(0xFF09C500)
                    : const Color(0xFFC50000),
                weight: FontWeight.w700,
              ),
            ),
            Positioned(
              left: 46,
              top: 11,
              width: 1.5,
              height: 28,
              child: ColoredBox(
                color: correct
                    ? const Color(0xFF74B271)
                    : const Color(0xFFB27171),
              ),
            ),
            Positioned.fill(
              left: 54,
              right: 53,
              child: TPText(
                text: answer,
                size: 20,
                color: correct
                    ? const Color(0xFF094707)
                    : const Color(0xFF05081D),
                weight: FontWeight.w500,
              ),
            ),
            Positioned(
              right: 7,
              top: correct ? 7 : 8,
              width: 34,
              height: 34,
              child: KeyedSubtree(
                key: ValueKey('tp-quiz-answer-badge-${letter.toLowerCase()}'),
                child: animateBadge
                    ? TPDialogMotion(
                        effect: TPDialogEffect.pop,
                        delay: Duration(milliseconds: correct ? 540 : 720),
                        child: badge,
                      )
                    : badge,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TPQuizRewardBulletins extends StatefulWidget {
  const _TPQuizRewardBulletins({super.key, required this.stage});

  final TPHomeStage stage;

  @override
  State<_TPQuizRewardBulletins> createState() => _TPQuizRewardBulletinsState();
}

class _TPQuizRewardBulletinsState extends State<_TPQuizRewardBulletins>
    with WidgetsBindingObserver {
  static const _frameInterval = Duration(milliseconds: 16);
  static const _framesPerPass = 320;
  static const _pillWidth = 315.0;
  static const _pillGap = 58.0;
  static const _lanePhases = [.45, 0.0];
  static const _cashMessages = [
    r'Just started and already earned **$32.65** from watching ads!',
    'A few videos in, and my balance is already growing.',
    r'Only been playing for a few minutes, and I’m already at **$ 18.35**.',
    'First day, first rewards — this feels good.',
    'A couple of ads later, I’ve got money in my balance.',
  ];
  static const _redMessages = [
    r'Almost there! I’m only **$0.51** away from cashing out.',
    'Almost ready to cash out. A few more ads to go!',
    'So close to hitting the withdrawal goal.',
    r'**$3.69** earned — just a few videos left.',
    r'Nearly at **$100.** Can’t wait to withdraw!',
  ];
  static const _goldMessages = [
    r'Payout received! **$100** was sent to my account.',
    r'Just withdrew **$100** successfully.',
    'My cashout went through — reward received!',
    r'**$200** paid out today, straight to my account.',
    'Withdrawal complete. My rewards are in.',
    'Got my payout after watching videos!',
    r'**$200** received — cashout successfully.',
    r'Successfully withdrew **$100** to PayPal.',
    'Payout confirmed. Time to keep earning.',
  ];

  late var _samples = _shuffledSamples();
  final _progress = ValueNotifier<double>(.5);
  Timer? _clock;
  var _frame = _framesPerPass ~/ 2;
  var _cycle = 0;
  var _allowMotion = false;
  var _reducedMotion = false;
  var _foreground = true;

  List<({String message, String avatar})> _shuffledSamples() {
    final messages = [
      ...switch (widget.stage) {
        TPHomeStage.cash => _cashMessages,
        TPHomeStage.redApple || TPHomeStage.withdrawal => _redMessages,
        TPHomeStage.goldApple => _goldMessages,
      },
    ]..shuffle();
    final avatars = List.generate(TPUserData.avatarCount, (index) => index + 1)
      ..shuffle();
    return [
      for (final (index, message) in messages.indexed)
        (
          message: message,
          avatar:
              'assets/image/rank_avatars/'
              'tp_rank_avatar_${avatars[index].toString().padLeft(2, '0')}.png',
        ),
    ];
  }

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    final lifecycle = binding.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    _allowMotion = TickerMode.valuesOf(context).enabled && !_reducedMotion;
    _syncClock();
  }

  @override
  void didUpdateWidget(_TPQuizRewardBulletins oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stage != oldWidget.stage) _samples = _shuffledSamples();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncClock();
  }

  void _syncClock() {
    if (!_allowMotion || !_foreground) {
      _clock?.cancel();
      _clock = null;
      return;
    }
    var previousTick = 0;
    _clock ??= Timer.periodic(_frameInterval, (timer) {
      final elapsed = _frame + timer.tick - previousTick;
      previousTick = timer.tick;
      final passes = elapsed ~/ _framesPerPass;
      _frame = elapsed % _framesPerPass;
      if (passes > 0) setState(() => _cycle += passes);
      _progress.value = _frame / _framesPerPass;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Semantics(
      container: true,
      label: 'Sample player activity',
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (lane, phase) in _lanePhases.indexed)
              SizedBox(
                key: ValueKey('tp-quiz-reward-bulletin-$lane'),
                height: 23,
                child: ClipRect(
                  child: _buildLane(lane, phase, constraints.maxWidth),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _buildLane(int lane, double phase, double viewportWidth) {
    final pillWidth = math.min(_pillWidth, viewportWidth);
    if (_reducedMotion) {
      return Align(
        alignment: lane == 0 ? Alignment.centerRight : Alignment.centerLeft,
        child: SizedBox(
          width: pillWidth,
          height: double.infinity,
          child: _TPQuizRewardBulletin(sample: _samples[lane]),
        ),
      );
    }

    final stride = pillWidth + _pillGap;
    final count = ((viewportWidth + pillWidth) / stride + phase).ceil();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var slot = 0; slot < count; slot++)
          Positioned(
            key: ValueKey(_cycle - slot),
            left: 0,
            top: 0,
            bottom: 0,
            width: pillWidth,
            child: ValueListenableBuilder<double>(
              valueListenable: _progress,
              child: _TPQuizRewardBulletin(
                sample:
                    _samples[((_cycle - slot) * _lanePhases.length + lane) %
                        _samples.length],
              ),
              // On each wrap the same pill advances one slot at the same x.
              builder: (context, progress, child) => Transform.translate(
                key: ValueKey(
                  'tp-quiz-reward-bulletin-flight-$lane-${_cycle - slot}',
                ),
                offset: Offset(
                  stride * (slot + progress - phase) - pillWidth,
                  0,
                ),
                child: child,
              ),
            ),
          ),
      ],
    );
  }
}

class _TPQuizRewardBulletin extends StatelessWidget {
  const _TPQuizRewardBulletin({required this.sample});

  final ({String message, String avatar}) sample;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F5),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: Row(
          children: [
            ClipOval(
              child: TPImg(name: sample.avatar, size: 16, fit: BoxFit.cover),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: TPFitText(
                align: TextAlign.start,
                span: TextSpan(
                  style: _tpQuizTextStyle(11, const Color(0xFF142016)),
                  children: [
                    for (final (index, part)
                        in sample.message.split('**').indexed)
                      TextSpan(
                        text: part,
                        style: index.isOdd
                            ? const TextStyle(
                                color: Color(0xFF009D17),
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                              )
                            : null,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TPQuizRewards extends StatelessWidget {
  const _TPQuizRewards({
    required this.onClaim,
    this.onClose,
    required this.amount,
    required this.stage,
    required this.requiresAd,
  });

  final VoidCallback onClaim;
  final VoidCallback? onClose;
  final double amount;
  final TPHomeStage? stage;
  final bool requiresAd;

  static const _green = Color(0xFF1BAD14);
  static const _brown = Color(0xFF5A1700);

  @override
  Widget build(BuildContext context) => TPDollarBalance.builder(
    builder: (context, balance) => _buildRewards(balance),
  );

  Widget _buildRewards(double balance) {
    final local = TPLocalProvider.instance;
    final stage = this.stage;
    final appleAsset = stage == null ? null : TPHomeProgress.appleAsset(stage);
    final withdrawal = stage == TPHomeStage.withdrawal;
    final target = switch (stage) {
      TPHomeStage.redApple => TPHomeProgress.redAppleGoal.toDouble(),
      TPHomeStage.goldApple => TPHomeProgress.goldAppleGoal.toDouble(),
      _ => TPPaymentConfig.firstWithdrawalAmount,
    };
    final collected = appleAsset == null ? balance : local.tp_pig_level_index;
    final outstanding = math.max(0.0, target - collected);
    final remaining = appleAsset == null
        ? TPPaymentConfig.money(outstanding)
        : _appleCount(outstanding);
    final received = appleAsset == null
        ? TPPaymentConfig.money(collected)
        : _appleCount(collected);
    final goal = appleAsset == null
        ? TPPaymentConfig.money(target, decimals: 0)
        : _appleCount(target);
    final apples = stage == TPHomeStage.goldApple
        ? 'Golden apples'
        : 'Red apples';
    final progressLabel = appleAsset == null
        ? 'Current Withdrawal Progress'
        : 'Apple Collection Progress';
    final hasReward = stage == null || amount > 0;
    final claimLabel = !hasReward
        ? 'Continue'
        : appleAsset == null
        ? 'Tap & Get Cash ${TPPaymentConfig.money(amount)}'
        : 'Collect ${apples.toLowerCase()}';
    final payoutLogo =
        TPPaymentConfig.paymentIndex(local.tp_account_seled_index) == 0
        ? 'tp_cash_paypal_idle'
        : 'tp_cash_cashapp_idle';
    return Stack(
      fit: StackFit.expand,
      children: [
        const TPImg(name: '$_tpQuizDialogArt/reward_frame.png'),
        const Positioned(
          left: 55,
          right: 55,
          top: 49,
          height: 31,
          child: _TPQuizHeading(text: 'Quiz Rewards', size: 22, color: _brown),
        ),
        Positioned(
          left: 20,
          right: 20,
          top: 103,
          height: stage == null ? null : 57,
          child: hasReward && appleAsset != null
              ? FittedBox(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TPImg(name: appleAsset, size: 52, fit: BoxFit.contain),
                      const SizedBox(width: 6),
                      TPText(
                        text: '+${_appleCount(amount)}',
                        size: 48,
                        color: _green,
                        weight: FontWeight.w900,
                      ),
                    ],
                  ),
                )
              : TPText(
                  text: hasReward
                      ? TPPaymentConfig.money(amount)
                      : 'Correct answer!',
                  size: hasReward ? 48 : 35,
                  color: _green,
                  weight: FontWeight.w900,
                ),
        ),
        if (withdrawal || appleAsset != null)
          Positioned(
            left: 19,
            right: 19,
            top: 164,
            height: 30,
            child: TPText(
              text: withdrawal ? 'Withdrawal in progress' : apples,
              size: 15,
              color: const Color(0xFF16090A),
              weight: FontWeight.w600,
            ),
          )
        else
          Positioned(
            left: 19,
            right: 19,
            top: 164,
            height: 30,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      text: 'Just ',
                      children: [
                        TextSpan(
                          text: remaining,
                          style: const TextStyle(color: _green),
                        ),
                        const TextSpan(text: ' Away From '),
                      ],
                    ),
                    style: _tpQuizTextStyle(15, const Color(0xFF16090A)),
                  ),
                  TPImg(
                    name: 'assets/image/cash/$payoutLogo.png',
                    width: 63,
                    height: 17,
                    fit: BoxFit.contain,
                  ),
                  const TPText(
                    text: ' Withdrawal!',
                    size: 15,
                    color: Color(0xFF16090A),
                    weight: FontWeight.normal,
                  ),
                ],
              ),
            ),
          ),
        if (!withdrawal) ...[
          Positioned(
            left: 28,
            right: 25,
            top: 198,
            height: 64,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3D7),
                border: Border.all(color: const Color(0xFFE9C37E)),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _TPQuizBonusColumn(
                      label: appleAsset == null ? 'Earned Bonus' : 'Collected',
                      amount: received,
                    ),
                  ),
                  const SizedBox(
                    width: 1,
                    height: 40,
                    child: ColoredBox(color: Color(0xFFD99E44)),
                  ),
                  Expanded(
                    child: _TPQuizBonusColumn(
                      label: appleAsset == null ? 'Pending Bonus' : 'Remaining',
                      amount: remaining,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 26,
            right: 26,
            top: 273,
            height: 29,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0xFFD2C9AE)),
                  _TPQuizRewardsProgressFill(
                    target: (collected / target).clamp(0, 1),
                  ),
                  Center(
                    child: TPText(
                      text: '$progressLabel: $received / $goal',
                      size: 12,
                      color: Colors.white,
                      weight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        Positioned(
          left: 26,
          right: 23,
          top: 321,
          height: 59,
          child: Semantics(
            button: true,
            hint: requiresAd ? 'Plays a rewarded ad' : null,
            child: Material(
              color: Colors.transparent,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFFFFFDC),
                      Color(0xFFFFCA36),
                      Color(0xFFFFB400),
                      Color(0xFFFFF39A),
                    ],
                    stops: [0, .43, .78, 1],
                  ),
                  borderRadius: BorderRadius.circular(34),
                  border: Border.all(color: const Color(0xFFD67403), width: 2),
                ),
                child: InkWell(
                  key: const ValueKey('tp-quiz-dialog-claim'),
                  borderRadius: BorderRadius.circular(34),
                  onTap: onClaim,
                  child: Center(
                    child: TPText(
                      text: claimLabel,
                      size: 22,
                      color: _brown,
                      weight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (requiresAd)
          const Positioned(
            right: 36,
            top: 313,
            child: IgnorePointer(child: ExcludeSemantics(child: TPAdBadge())),
          ),
        if (onClose case final close?)
          Positioned(
            right: 3,
            top: 39,
            child: TPDialogCloseButton(
              key: const ValueKey('tp-quiz-reward-close'),
              color: _brown,
              onPressed: close,
            ),
          ),
      ],
    );
  }

  String _appleCount(double value) =>
      value.toStringAsFixed(value % 1 == 0 ? 0 : 2);
}

/// 先展示卡片，随后填充画板既有的进度。
class _TPQuizRewardsProgressFill extends StatelessWidget {
  const _TPQuizRewardsProgressFill({required this.target});

  final double target;

  @override
  Widget build(BuildContext context) {
    final paint = DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF3991FD),
        border: Border.all(color: const Color(0xFF0368F0)),
        borderRadius: BorderRadius.circular(24),
      ),
    );
    Widget fill(double value, Widget? child) => FractionallySizedBox(
      key: const ValueKey('tp-quiz-rewards-progress-fill'),
      widthFactor: value,
      heightFactor: .87,
      child: child,
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: MediaQuery.disableAnimationsOf(context)
          ? fill(target, paint)
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 1050),
              curve: const Interval(350 / 1050, 1, curve: Curves.easeOutCubic),
              child: paint,
              builder: (context, value, child) => fill(value * target, child),
            ),
    );
  }
}

class _TPQuizBonusColumn extends StatelessWidget {
  const _TPQuizBonusColumn({required this.label, required this.amount});

  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TPText(
          text: label,
          size: 15,
          color: Colors.black,
          weight: FontWeight.normal,
        ),
        const SizedBox(height: 3),
        TPText(
          text: amount,
          size: 15,
          color: _TPQuizRewards._green,
          weight: FontWeight.bold,
        ),
      ],
    );
  }
}

class _TPQuizContinuePanel extends StatelessWidget {
  const _TPQuizContinuePanel({
    required this.highlighted,
    required this.onContinue,
  });

  final bool highlighted;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xD9000000),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (highlighted)
            const Positioned(
              left: 16,
              right: 16,
              top: 10,
              height: 40,
              child: _TPQuizHeading(
                text: 'Continue !',
                size: 30,
                color: Color(0xFFF6FF00),
              ),
            ),
          Positioned(
            left: 67,
            top: 55,
            width: 176,
            height: 176,
            child: TPDialogMotion(
              effect: highlighted
                  ? TPDialogEffect.celebration
                  : TPDialogEffect.fade,
              child: Opacity(
                opacity: highlighted ? 1 : .25,
                child: const TPImg(
                  name: '$_tpQuizDialogArt/continue_mascot.png',
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 29,
            child: TPText(
              text: 'Answering & Earning',
              size: 20,
              color: highlighted ? Colors.white : const Color(0x8AFFFFFF),
              weight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      label: 'Continue quiz',
      child: GestureDetector(
        key: const ValueKey('tp-quiz-dialog-continue'),
        onTap: onContinue,
        child: panel,
      ),
    );
  }
}

class _TPQuizTip extends StatelessWidget {
  const _TPQuizTip({
    required this.title,
    required this.body,
    required this.onPressed,
    this.arrowAtTop = false,
    this.centeredTitle = false,
  });

  final String title;
  final TextSpan body;
  final VoidCallback onPressed;
  final bool arrowAtTop;
  final bool centeredTitle;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const ValueKey('tp-quiz-dialog-tip'),
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: CustomPaint(
          painter: _TPQuizTipBackground(arrowAtTop),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              centeredTitle ? 28 : 18,
              arrowAtTop ? 23 : 14,
              centeredTitle ? 28 : 14,
              arrowAtTop ? 8 : 15,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: arrowAtTop ? 40 : 24,
                  child: TPFitText(
                    span: TextSpan(
                      text: title,
                      style: _tpQuizTextStyle(
                        18,
                        Colors.white,
                        FontWeight.w600,
                      ),
                    ),
                    align: centeredTitle ? TextAlign.center : TextAlign.left,
                    maxLines: arrowAtTop ? 2 : 1,
                  ),
                ),
                SizedBox(height: arrowAtTop ? 8 : 10),
                Flexible(
                  child: TPFitText(
                    span: TextSpan(
                      style: _tpQuizTextStyle(14, Colors.white),
                      children: [body],
                    ),
                    align: TextAlign.left,
                    maxLines: centeredTitle ? 5 : 3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TPQuizTipBackground extends CustomPainter {
  const _TPQuizTipBackground(this.arrowAtTop);

  final bool arrowAtTop;

  @override
  void paint(Canvas canvas, Size size) {
    final top = arrowAtTop ? 10.0 : .5;
    final bottom = size.height - (arrowAtTop ? .5 : 10);
    const tipX = 48.0;
    const radius = 11.0;
    final path = Path()
      ..moveTo(radius, top)
      ..quadraticBezierTo(.5, top, .5, top + radius)
      ..lineTo(.5, bottom - radius)
      ..quadraticBezierTo(.5, bottom, radius, bottom);
    if (!arrowAtTop) {
      path
        ..lineTo(tipX - 7, bottom)
        ..lineTo(tipX - 1.5, size.height - 1)
        ..quadraticBezierTo(tipX, size.height, tipX + 1.5, size.height - 1)
        ..lineTo(tipX + 7, bottom);
    }
    path
      ..lineTo(size.width - radius, bottom)
      ..quadraticBezierTo(
        size.width - .5,
        bottom,
        size.width - .5,
        bottom - radius,
      )
      ..lineTo(size.width - .5, top + radius)
      ..quadraticBezierTo(size.width - .5, top, size.width - radius, top);
    if (arrowAtTop) {
      path
        ..lineTo(tipX + 7, top)
        ..lineTo(tipX + 1.5, 1)
        ..quadraticBezierTo(tipX, 0, tipX - 1.5, 1)
        ..lineTo(tipX - 7, top);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF476AC7), Color(0xFF23C36B)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xAFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant _TPQuizTipBackground oldDelegate) {
    return arrowAtTop != oldDelegate.arrowAtTop;
  }
}

class _TPQuizHeading extends StatelessWidget {
  const _TPQuizHeading({
    required this.text,
    required this.size,
    required this.color,
  });

  final String text;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text,
        style: _tpQuizTextStyle(
          size,
          color,
          FontWeight.w900,
        ).copyWith(fontStyle: size == 22 ? FontStyle.italic : FontStyle.normal),
      ),
    );
  }
}

TextStyle _tpQuizTextStyle(
  double size,
  Color color, [
  FontWeight weight = FontWeight.normal,
]) {
  return TextStyle(
    fontFamily: TPFonts.family,
    fontSize: size,
    height: 1.05,
    color: color,
    fontWeight: weight,
    decoration: TextDecoration.none,
  );
}
