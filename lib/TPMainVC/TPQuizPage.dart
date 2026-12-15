import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../TPBase/TPMainTabViewport.dart';
import '../TPDialog/TPDialogWidgets.dart';
import '../TPDialog/TPDialogs.dart';
import '../TPDialog/TPQuizDialogs.dart';
import '../TPDialog/TPRewardDialogs.dart';
import '../TPTool/TPDiceProgress.dart';
import '../TPTool/TPGameProgress.dart';
import '../TPTool/TPHomeProgress.dart';
import '../TPTool/TPImg.dart';
import '../TPTool/TPLocalProvider.dart';
import '../TPTool/TPLogger.dart';
import '../TPTool/TPQuizQuestionBank.dart';
import '../TPTool/TPResponsive.dart';
import '../TPTool/TPText.dart';
import 'TPHomePage.dart';
import 'TPHomeTree.dart';
import 'TPQuizDiceGuide.dart';
import 'TPQuizPageBulletin.dart';

const _tpQuizAssets = 'assets/image/quiz';

class TPQuizBackdrop extends StatelessWidget {
  const TPQuizBackdrop({super.key});

  @override
  Widget build(BuildContext context) => const TPMainTabBackdrop(
    backgroundColor: Colors.white,
    child: TPImg(
      name: '$_tpQuizAssets/tp_quiz_background.png',
      fit: BoxFit.cover,
    ),
  );
}

typedef TPQuizGuide = ({
  int questionIndex,
  Future<void> Function(
    TPHomeStage stage,
    double prize,
    Future<void> Function(double amount) showPayout,
  )
  onClaimReward,
});

class TPQuizPage extends StatefulWidget {
  const TPQuizPage({
    super.key,
    this.onCash,
    this.onDice,
    this.scrollController,
    this.guide,
    this.isOnboarding = false,
    this.earnsDice = true,
    this.initialQuestionIndex = 0,
    this.onCorrectRewardSettled,
  });

  final VoidCallback? onCash;
  final VoidCallback? onDice;
  final ScrollController? scrollController;
  final TPQuizGuide? guide;
  final bool isOnboarding;
  final bool earnsDice;
  final int initialQuestionIndex;
  final Future<void> Function()? onCorrectRewardSettled;

  @override
  State<TPQuizPage> createState() => _TPQuizPageState();
}

class _TPQuizPageState extends State<TPQuizPage> with WidgetsBindingObserver {
  final _regularBoard = GlobalKey<_TPQuizBoardState>();
  final _guideBoard = GlobalKey<_TPQuizBoardState>();
  final _balanceCard = GlobalKey();
  final _diceMilestones = GlobalKey();
  final _diceProgress = TPDiceProgress.instance;
  SharedPreferences? _preferences;
  bool _isVisible = false;
  bool _firstDiceGuideScheduled = false;
  bool _showingFirstDiceGuide = false;
  var _acknowledgedDiceMilestone = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadDiceProgress());
  }

  Future<void> _loadDiceProgress() async {
    try {
      await _diceProgress.load();
      final preferences = await SharedPreferences.getInstance();
      if (!mounted) return;
      _preferences = preferences;
      _scheduleFirstDiceGuide();
    } catch (error) {
      ASLogger.instance.warning('Unable to load Quiz dice progress: $error');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isVisible = TickerMode.valuesOf(context).enabled;
    ModalRoute.isCurrentOf(context);
    _scheduleFirstDiceGuide();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _scheduleFirstDiceGuide();
  }

  bool get _canShowFirstDiceGuide {
    final preferences = _preferences;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    // 第三题已保存但引导尚未展示时，重进答题页仍可以补显示。
    return mounted &&
        _isVisible &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
        !widget.isOnboarding &&
        widget.guide == null &&
        widget.earnsDice &&
        widget.onDice != null &&
        !_showingFirstDiceGuide &&
        _diceProgress.throwsLeft > 0 &&
        _diceProgress.quizCorrectAnswers ==
            TPDiceProgress.correctAnswersPerThrow &&
        preferences != null &&
        preferences.getBool(TPDiceProgress.quizDiceGuideSeenKey) != true;
  }

  void _scheduleFirstDiceGuide() {
    if (!_canShowFirstDiceGuide || _firstDiceGuideScheduled) return;
    _firstDiceGuideScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _firstDiceGuideScheduled = false;
      if (_canShowFirstDiceGuide &&
          _regularBoard.currentState?._selectedAnswer == null &&
          ModalRoute.of(context)?.isCurrent == true) {
        unawaited(_showFirstDiceGuide());
      }
    });
    binding.ensureVisualUpdate();
  }

  Future<void> _showFirstDiceGuide() async {
    var bounds = TPDialogStage.visibleBoundsOf(context, _diceMilestones);
    if (bounds == null) {
      final milestoneContext = _diceMilestones.currentContext;
      if (milestoneContext == null) return;
      await Scrollable.ensureVisible(milestoneContext);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          !_canShowFirstDiceGuide ||
          _regularBoard.currentState?._selectedAnswer != null ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      bounds = TPDialogStage.visibleBoundsOf(context, _diceMilestones);
      if (bounds == null) return;
    }

    _showingFirstDiceGuide = true;
    try {
      final guide = showTPQuizDiceGuide(context, progressBounds: bounds);
      unawaited(_rememberFirstDiceGuide());
      if (await guide == true && mounted) _openDice();
    } catch (error) {
      ASLogger.instance.warning('Unable to show the Quiz dice guide: $error');
    } finally {
      _showingFirstDiceGuide = false;
    }
  }

  Future<void> _rememberFirstDiceGuide() async {
    try {
      if (!await _preferences!.setBool(
        TPDiceProgress.quizDiceGuideSeenKey,
        true,
      )) {
        ASLogger.instance.warning('Unable to save the Quiz dice guide state');
      }
    } catch (error) {
      ASLogger.instance.warning(
        'Unable to save the Quiz dice guide state: $error',
      );
    }
  }

  void _openDice() {
    final visitDice = widget.onDice;
    if (visitDice == null) return;
    setState(() {
      _acknowledgedDiceMilestone =
          _diceProgress.quizCorrectAnswers ~/
          TPDiceProgress.correctAnswersPerThrow;
    });
    visitDice();
  }

  Future<void> _onCorrectRewardSettled() async {
    await widget.onCorrectRewardSettled?.call();
    _scheduleFirstDiceGuide();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final board = widget.guide == null ? _regularBoard : _guideBoard;
    final local = TPLocalProvider.instance;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => board.currentState?._resetHint(),
      onPointerSignal: (_) => board.currentState?._resetHint(),
      child: TPMainTabViewport(
        scrollKey: const PageStorageKey('tp-quiz-scroll'),
        controller: widget.scrollController,
        child: Column(
          children: [
            TPHomeHeader(
              onCash: widget.onCash,
              balanceKey: _balanceCard,
              showHomeStage: true,
            ),
            const SizedBox(height: 25),
            ListenableBuilder(
              listenable: _diceProgress,
              builder: (context, _) {
                final answers = _diceProgress.quizCorrectAnswers;
                final milestone =
                    answers ~/ TPDiceProgress.correctAnswersPerThrow;
                final guideDice =
                    widget.earnsDice &&
                    widget.guide == null &&
                    _diceProgress.throwsLeft > 0 &&
                    milestone > _acknowledgedDiceMilestone;
                return _TPQuizMilestones(
                  key: _diceMilestones,
                  correctAnswers: answers,
                  diceCount: _diceProgress.throwsLeft,
                  onDice: guideDice && widget.onDice != null ? _openDice : null,
                );
              },
            ),
            ListenableBuilder(
              listenable: local,
              builder: (context, child) => _TPQuizBoard(
                key: board,
                balanceCard: _balanceCard,
                stage: TPHomeStage.current(local),
                guide: widget.guide,
                isOnboarding: widget.isOnboarding || widget.guide != null,
                earnsDice: widget.earnsDice,
                initialQuestionIndex: widget.initialQuestionIndex,
                onCorrectRewardSettled: _onCorrectRewardSettled,
              ),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}

class _TPQuizMilestones extends StatelessWidget {
  const _TPQuizMilestones({
    super.key,
    required this.correctAnswers,
    required this.diceCount,
    required this.onDice,
  });

  static const _markerLefts = [52.0, 164.0, 281.0];
  static const _markerWidth = 43.125;
  static const _fillLeft = 16.0;
  static final _fillStops = [
    _fillLeft,
    for (final left in _markerLefts) left + _markerWidth / 2,
  ];

  final int correctAnswers;
  final int diceCount;
  final VoidCallback? onDice;

  @override
  Widget build(BuildContext context) {
    const answersPerDie = TPDiceProgress.correctAnswersPerThrow;
    final answersPerGroup = answersPerDie * _markerLefts.length;
    final groupProgress = correctAnswers % answersPerGroup;
    final groupStart = correctAnswers - groupProgress;
    final reached = groupProgress ~/ answersPerDie;
    final nextMilestone = groupStart + (reached + 1) * answersPerDie;
    final betweenMarkers = (groupProgress % answersPerDie) / answersPerDie;
    final fillWidth =
        _fillStops[reached] +
        (_fillStops[reached + 1] - _fillStops[reached]) * betweenMarkers -
        _fillLeft;
    return SizedBox(
      height: 75,
      width: 375,
      child: Stack(
        children: [
          Positioned(
            left: 15,
            right: 15,
            top: 15,
            height: 16,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF7698B9),
                borderRadius: BorderRadius.circular(44),
                border: Border.all(color: const Color(0xFFDBEBF9), width: 2),
              ),
            ),
          ),
          if (fillWidth > 0) ...[
            Positioned(
              left: _fillLeft,
              width: fillWidth,
              top: 16,
              height: 14,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.circular(26)),
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xFFFF7B00), Color(0xFFFFE500)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: _fillLeft + 2,
              width: fillWidth - 4,
              top: 17,
              height: 11,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.circular(47)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Color(0x00FFFAD5)],
                    stops: [0, 0.41],
                  ),
                ),
              ),
            ),
          ],
          for (final (index, left) in _markerLefts.indexed) ...[
            Positioned(
              left: left,
              top: 0,
              width: _markerWidth,
              height: 46,
              child: TPImg(
                name: index < reached
                    ? '$_tpQuizAssets/tp_quiz_milestone_done.png'
                    : '$_tpQuizAssets/tp_quiz_milestone.png',
              ),
            ),
            if (index < reached)
              Positioned(
                left: left + 8.63,
                top: 13.18,
                width: 27.07,
                height: 21.38,
                child: const TPImg(
                  name: '$_tpQuizAssets/tp_quiz_milestone_check.png',
                ),
              ),
            Positioned(
              left: left,
              top: index < reached ? 31 : 30,
              width: _markerWidth,
              height: 18,
              child: TPText(
                text: '${groupStart + (index + 1) * answersPerDie}',
                size: 14,
                color: const Color(0xFF201C1C),
                weight: FontWeight.w600,
              ),
            ),
          ],
          Positioned(
            left: 15,
            right: 15,
            top: 48,
            height: 16,
            child: Semantics(
              liveRegion: true,
              label: 'Correct answers and next die milestone',
              child: TPText(
                key: const ValueKey('tp-quiz-dice-progress'),
                text: '$correctAnswers/$nextMilestone',
                size: 12,
                color: const Color(0xFF201C1C),
                weight: FontWeight.w600,
              ),
            ),
          ),
          if (onDice case final visitDice?)
            Positioned(
              right: 22,
              bottom: 0,
              width: 82,
              height: 29,
              child: _TPQuizDiceGuide(
                key: ValueKey('tp-quiz-dice-guide'),
                milestone: correctAnswers ~/ answersPerDie,
                count: diceCount,
                onTap: visitDice,
              ),
            ),
        ],
      ),
    );
  }
}

class _TPQuizDiceGuide extends StatelessWidget {
  const _TPQuizDiceGuide({
    super.key,
    required this.milestone,
    required this.count,
    required this.onTap,
  });

  final int milestone;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Semantics(
      label: 'Use a die',
      button: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Material(
              color: const Color(0xFFFFE67A),
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: const BorderSide(color: Color(0xFFFFA723), width: 2),
              ),
              child: InkWell(
                borderRadius: radius,
                onTap: onTap,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const TPImg(
                      name: '$_tpQuizAssets/tp_quiz_milestone.png',
                      size: 28,
                    ),
                    TPText(
                      text: '×$count',
                      size: 13,
                      color: const Color(0xFF6E2903),
                      weight: FontWeight.bold,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: -9,
            bottom: -5,
            width: 33,
            height: 33,
            child: _TPQuizHand(key: ValueKey(milestone)),
          ),
        ],
      ),
    );
  }
}

class _TPQuizHand extends StatelessWidget {
  const _TPQuizHand({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TPDialogTapHint(
      delay: Duration.zero,
      builder: (context, pressure) => Transform.translate(
        offset: Offset(-7 * pressure, -5 * pressure),
        child: const TPImg(name: 'assets/image/onboarding/11_16/hand.png'),
      ),
    ),
  );
}

class _TPQuizBoard extends StatefulWidget {
  const _TPQuizBoard({
    super.key,
    required this.balanceCard,
    required this.stage,
    required this.isOnboarding,
    required this.earnsDice,
    required this.initialQuestionIndex,
    required this.onCorrectRewardSettled,
    this.guide,
  });

  final GlobalKey balanceCard;
  final TPHomeStage stage;
  final TPQuizGuide? guide;
  final bool isOnboarding;
  final bool earnsDice;
  final int initialQuestionIndex;
  final Future<void> Function()? onCorrectRewardSettled;

  @override
  State<_TPQuizBoard> createState() => _TPQuizBoardState();
}

class _TPQuizBoardState extends State<_TPQuizBoard>
    with WidgetsBindingObserver {
  static const _hintDelay = Duration(seconds: 3);

  late Future<List<TPQuizQuestion>> _bank = _loadBank();
  late final Future<TPGameProgress?> _gameFuture;
  TPGameProgress? _game;
  late int _questionIndex = widget.initialQuestionIndex;
  int? _selectedAnswer;
  bool _answerAccepted = false;
  Timer? _hintTimer;
  Completer<void>? _resumeReward;
  bool _canShowQuestion = false;
  bool _isVisible = false;
  bool _isForeground = true;
  bool _showHint = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _gameFuture = _loadGame();
  }

  @override
  void didUpdateWidget(_TPQuizBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuestionIndex != oldWidget.initialQuestionIndex) {
      _questionIndex = widget.initialQuestionIndex;
      _showHint = false;
      _scheduleHint();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (_isVisible == visible) return;
    _isVisible = visible;
    _showHint = false;
    if (_isVisible && _isForeground) _completeResumeReward();
    _scheduleHint();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (_isVisible && _isForeground) _completeResumeReward();
    _resetHint();
  }

  void _completeResumeReward() {
    final pending = _resumeReward;
    _resumeReward = null;
    pending?.complete();
  }

  void _scheduleHint() {
    _hintTimer?.cancel();
    if (!_isVisible ||
        !_isForeground ||
        !_canShowQuestion ||
        _selectedAnswer != null) {
      return;
    }
    _hintTimer = Timer(_hintDelay, () {
      if (_selectedAnswer == null) setState(() => _showHint = true);
    });
  }

  void _resetHint() {
    if (_selectedAnswer != null) return;
    if (_showHint) setState(() => _showHint = false);
    _scheduleHint();
  }

  Future<TPGameProgress?> _loadGame() async {
    try {
      final config = await TPGameProgress.load();
      if (mounted) setState(() => _game = config);
      return config;
    } catch (error) {
      ASLogger.instance.warning('Unable to load Quiz rewards: $error');
      return null;
    }
  }

  Future<List<TPQuizQuestion>> _loadBank() async {
    final asset = await DefaultAssetBundle.of(
      context,
    ).load(TPQuizQuestionBank.asset);
    return TPQuizQuestionBank.decode(Uint8List.sublistView(asset));
  }

  void _chooseAnswer(int answer, int correctIndex, int questionCount) {
    if (_selectedAnswer != null) return;
    _hintTimer?.cancel();
    final guide = widget.guide;
    final correct = guide != null || answer == correctIndex;
    setState(() {
      _selectedAnswer = answer;
      _answerAccepted = correct;
      _showHint = false;
    });
    unawaited(_rewardAndAdvance(questionCount, correct: correct, guide: guide));
  }

  Future<void> _rewardAndAdvance(
    int questionCount, {
    required bool correct,
    required TPQuizGuide? guide,
  }) async {
    final onCorrectRewardSettled = widget.onCorrectRewardSettled;
    try {
      final saved =
          guide == null &&
          correct &&
          widget.earnsDice &&
          await _recordCorrectAnswer();
      final config = _game ?? await _gameFuture;
      while (mounted && (!_isVisible || !_isForeground)) {
        await (_resumeReward ??= Completer<void>()).future;
      }
      if (!mounted) return;
      final stage = TPHomeStage.current(TPLocalProvider.instance);
      final prize = config == null ? null : TPHomeProgress.offer(config, stage);
      final claim = await TPDialogs.showQuizAnswerReward(
        context,
        stage: stage,
        amount: prize,
        requireClaim: widget.isOnboarding,
      );
      if (claim == true && prize != null) {
        if (guide != null) {
          await guide.onClaimReward(
            stage,
            prize,
            (amount) => _showPayout(stage, amount),
          );
        } else {
          final reward = await TPHomeProgress.settleReward(stage, prize);
          if (reward != null) {
            await _showPayout(stage, reward.displayAmount);
          }
        }
      }
      if (saved && mounted) await onCorrectRewardSettled?.call();
    } catch (error) {
      ASLogger.instance.warning('Unable to settle Quiz reward: $error');
    } finally {
      if (mounted) _advanceQuestion(questionCount, guided: guide != null);
    }
  }

  Future<void> _showPayout(TPHomeStage stage, double amount) async {
    if (!mounted) return;
    final local = TPLocalProvider.instance;
    await TPDialogs.showHomeEarnings(
      context,
      stage: stage,
      amount: amount,
      paymentIndex: local.tp_account_seled_index,
      balanceBounds: TPDialogStage.visibleBoundsOf(context, widget.balanceCard),
      balanceCard: TPHomeBalance(
        onCash: null,
        progress: const AlwaysStoppedAnimation<double>(1),
        rewardStage: stage,
        startingBalance: stage == TPHomeStage.cash
            ? local.tp_dolas_number - amount
            : null,
        rollMilliseconds: TPEarningsAnimation.balanceRollMilliseconds,
      ),
      tree: TPHomeTree.poster(stage),
      directAnimation: true,
    );
  }

  void _advanceQuestion(int questionCount, {bool guided = false}) {
    setState(() {
      if (!guided) _questionIndex = (_questionIndex + 1) % questionCount;
      _selectedAnswer = null;
      _answerAccepted = false;
      _showHint = false;
    });
    _scheduleHint();
  }

  Future<bool> _recordCorrectAnswer() async {
    try {
      await TPDiceProgress.instance.recordCorrectAnswer();
      return true;
    } catch (error) {
      ASLogger.instance.warning('Unable to save Quiz dice progress: $error');
      return false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hintTimer?.cancel();
    _completeResumeReward();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _bank,
      builder: (context, snapshot) {
        final questions = snapshot.data;
        final index = widget.guide?.questionIndex ?? _questionIndex;
        final question = questions == null
            ? null
            : questions[index % questions.length];
        if (_canShowQuestion != (question != null)) {
          _canShowQuestion = question != null;
          _scheduleHint();
        }
        return _buildBoard(
          question: question,
          onAnswer: question == null || questions == null
              ? null
              : (answer) => _chooseAnswer(
                  answer,
                  question.correctIndex,
                  questions.length,
                ),
          loadFailed:
              snapshot.connectionState == ConnectionState.done &&
              snapshot.hasError,
        );
      },
    );
  }

  Widget _buildBoard({
    required TPQuizQuestion? question,
    required ValueChanged<int>? onAnswer,
    bool loadFailed = false,
  }) {
    const boardHeight = 462.0;
    const bulletinTop = 408.0;
    final revealed = _selectedAnswer != null;
    final showHint = _showHint && !revealed;
    final rewardStage = widget.stage == TPHomeStage.withdrawal
        ? TPHomeStage.redApple
        : widget.stage;
    final apple = TPHomeProgress.appleAsset(rewardStage);
    final config = _game;
    final local = TPLocalProvider.instance;
    return SizedBox(
      width: 375,
      height: boardHeight,
      child: Stack(
        children: [
          const Positioned(
            left: 8,
            top: 0,
            width: 360,
            height: boardHeight,
            child: TPImg(name: '$_tpQuizAssets/tp_quiz_board.png'),
          ),
          const Positioned(
            left: 113,
            right: 113,
            top: 45.5,
            height: 42,
            child: TPFitText(
              span: TextSpan(
                text: 'Quiz',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: Color(0xFF7E3003),
                  shadows: [
                    Shadow(
                      color: Color(0xFFFFF7CD),
                      offset: Offset(0, 1.2),
                      blurRadius: 1.2,
                    ),
                  ],
                ),
              ),
              align: TextAlign.center,
            ),
          ),
          Positioned(
            left: 37,
            top: 115,
            width: 302,
            height: 151,
            child: apple == null
                ? const TPImg(name: '$_tpQuizAssets/tp_quiz_question.png')
                : _TPQuizApplePanel(apple: apple),
          ),
          if (revealed)
            const Positioned(
              left: 52,
              top: 126,
              width: 278,
              height: 114,
              child: TPImg(
                name:
                    'assets/image/dialog/quiz/tp_quiz_dialog_question_glow.png',
              ),
            ),
          Positioned(
            left: 56,
            right: 60,
            top: 159,
            height: 47,
            child: loadFailed
                ? TextButton(
                    onPressed: () => setState(() => _bank = _loadBank()),
                    child: const Text(
                      'Retry loading Quiz',
                      style: TextStyle(color: Colors.white),
                    ),
                  )
                : TPText(
                    key: const ValueKey('tp-quiz-question'),
                    text: question?.prompt ?? 'Loading Quiz…',
                    size: 20,
                    color: Colors.white,
                    weight: FontWeight.w500,
                    maxLines: 2,
                  ),
          ),
          if (question != null && onAnswer != null)
            for (final (index, letter) in ['A', 'B'].indexed)
              Positioned(
                left: 41,
                top: 278.5 + 60 * index,
                width: 289,
                child: _TPQuizAnswer(
                  key: ValueKey('tp-quiz-answer-${letter.toLowerCase()}'),
                  letter: letter,
                  label: question.options[index],
                  selected: _selectedAnswer == index,
                  guideHighlight: showHint && question.correctIndex == index,
                  revealedCorrect: _selectedAnswer == index
                      ? _answerAccepted
                      : null,
                  onPressed: revealed ? null : () => onAnswer(index),
                ),
              ),
          if (showHint && question != null)
            Positioned(
              right: 32,
              top: 301.5 + 60 * question.correctIndex,
              width: 52,
              height: 46,
              child: const _TPQuizHand(key: ValueKey('tp-quiz-answer-hint')),
            ),
          if (config != null)
            Positioned(
              left: 0,
              right: 0,
              top: bulletinTop,
              height: TPQuizPageBulletin.height,
              child: TPQuizPageBulletin(
                config: config,
                stage: widget.stage,
                dollarBalance: local.tp_dolas_number,
                applesCollected: local.tp_pig_level_index,
              ),
            ),
        ],
      ),
    );
  }
}

class _TPQuizApplePanel extends StatelessWidget {
  const _TPQuizApplePanel({required this.apple});

  final String apple;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: const Color(0xFFFFCC57), width: 2),
      gradient: const RadialGradient(
        center: Alignment(0, -.15),
        radius: .86,
        colors: [Color(0xFFAD6305), Color(0xFF4B2304)],
      ),
    ),
    child: Stack(
      children: [
        Positioned(
          left: 12,
          bottom: 10,
          child: Transform.rotate(
            angle: -.24,
            child: TPImg(name: apple, size: 36, fit: BoxFit.contain),
          ),
        ),
        Positioned(
          left: 35,
          bottom: 7,
          child: TPImg(name: apple, size: 26, fit: BoxFit.contain),
        ),
        Positioned(
          right: 13,
          bottom: 10,
          child: Transform.rotate(
            angle: .21,
            child: TPImg(name: apple, size: 36, fit: BoxFit.contain),
          ),
        ),
        Positioned(
          right: 35,
          bottom: 7,
          child: TPImg(name: apple, size: 26, fit: BoxFit.contain),
        ),
      ],
    ),
  );
}

class _TPQuizAnswer extends StatelessWidget {
  const _TPQuizAnswer({
    super.key,
    required this.letter,
    required this.label,
    required this.selected,
    this.guideHighlight = false,
    this.revealedCorrect,
    required this.onPressed,
  });

  final String letter;
  final String label;
  final bool selected;
  final bool guideHighlight;
  final bool? revealedCorrect;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (revealedCorrect case final correct?) {
      return SizedBox(
        height: 57,
        child: Center(
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: TPQuizAnswerResult(
              letter: letter,
              answer: label,
              correct: correct,
              selected: selected,
            ),
          ),
        ),
      );
    }
    const radius = BorderRadius.all(Radius.circular(12));
    final highlight = guideHighlight || selected;
    final letterColor = highlight
        ? const Color(0xFF109618)
        : const Color(0xFF626672);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: SizedBox(
            height: 57,
            child: Center(
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                height: 50,
                decoration: BoxDecoration(
                  color: highlight
                      ? const Color(0xFFE6FCE0)
                      : const Color(0xFFF5F7F9),
                  borderRadius: radius,
                  border: Border.all(
                    color: highlight ? const Color(0xFF31ED28) : Colors.white,
                    width: 2,
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 7,
                      top: 0,
                      bottom: 0,
                      width: 34,
                      child: TPText(
                        text: letter,
                        size: 20,
                        color: letterColor,
                        weight: FontWeight.bold,
                      ),
                    ),
                    Positioned(
                      left: 44,
                      top: 9,
                      width: 1.5,
                      height: 28,
                      child: ColoredBox(
                        color: highlight
                            ? const Color(0xFF7AB87D)
                            : const Color(0xFFB6B9BC),
                      ),
                    ),
                    Positioned.fill(
                      left: 48,
                      right: 48,
                      child: TPText(
                        text: label,
                        size: 20,
                        color: const Color(0xFF05081D),
                        weight: FontWeight.w500,
                      ),
                    ),
                    if (guideHighlight)
                      const Positioned(
                        right: 10,
                        top: 0,
                        bottom: 0,
                        child: Icon(
                          Icons.check_circle,
                          color: Color(0xFF5CC823),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
