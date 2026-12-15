import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../TPTool/TPGameProgress.dart';
import '../TPTool/TPHomeProgress.dart';
import '../TPTool/TPPaymentConfig.dart';
import '../TPTool/TPResponsive.dart';

/// Scrolls locally generated Quiz activity in two staggered lanes.
class TPQuizPageBulletin extends StatefulWidget {
  const TPQuizPageBulletin({
    super.key = const ValueKey('tp-quiz-page-bulletin'),
    required this.config,
    required this.stage,
    required this.dollarBalance,
    required this.applesCollected,
  });

  final TPGameProgress config;
  final TPHomeStage stage;
  final double dollarBalance;
  final double applesCollected;

  static const _laneHeight = 19.0;
  static const _laneGap = 11.0;
  static const height = _laneHeight * 2 + _laneGap;

  @override
  State<TPQuizPageBulletin> createState() => _TPQuizPageBulletinState();
}

typedef _QuizActivity = ({String player, int answers, String? reward});
typedef _QuizFlight = ({int id, _QuizActivity activity});

class _TPQuizPageBulletinState extends State<TPQuizPageBulletin>
    with WidgetsBindingObserver {
  static const _frameInterval = Duration(milliseconds: 16);
  // Preserve scroll speed with the wider gap between messages.
  static const _framesBetweenMessages = 280;
  static const _reducedMotionInterval = Duration(seconds: 8);
  static const _stripWidth = 311.0;
  static const _stripGap = 80.0;
  static const _laneDelays = [0.0, .43];
  static const _nameCharacters =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  final _random = Random();
  final _laneProgress = ValueNotifier<double>(.5);
  final _lanes = List.generate(_laneDelays.length, (_) => <_QuizFlight>[]);
  late List<_QuizActivity> _staticActivities = _sampleBatch();
  Timer? _timer;
  var _frame = _framesBetweenMessages ~/ 2;
  var _nextId = 0;
  var _visible = false;
  var _foreground = true;
  var _reduceMotion = false;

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
    _visible = TickerMode.valuesOf(context).enabled;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion != reduceMotion) {
      _stopTimer();
      _reduceMotion = reduceMotion;
      if (reduceMotion) _staticActivities = _sampleBatch();
    }
    _syncTimer();
  }

  @override
  void didUpdateWidget(TPQuizPageBulletin oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_reduceMotion &&
        (widget.config != oldWidget.config ||
            widget.stage != oldWidget.stage ||
            widget.dollarBalance != oldWidget.dollarBalance ||
            widget.applesCollected != oldWidget.applesCollected)) {
      _staticActivities = _sampleBatch();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncTimer();
  }

  void _syncTimer() {
    if (!_visible || !_foreground) {
      _stopTimer();
      return;
    }
    _timer ??= _reduceMotion
        ? Timer.periodic(_reducedMotionInterval, (_) {
            setState(() => _staticActivities = _sampleBatch());
          })
        : _startFlightClock();
  }

  Timer _startFlightClock() {
    var previousTick = 0;
    return Timer.periodic(_frameInterval, (timer) {
      // Timer ticks preserve the travel distance when the platform skips a callback.
      final nextFrame = _frame + timer.tick - previousTick;
      previousTick = timer.tick;
      _frame = nextFrame % _framesBetweenMessages;
      final arrivals = nextFrame ~/ _framesBetweenMessages;
      if (arrivals > 0 && _lanes.first.isNotEmpty) {
        setState(() {
          for (final flights in _lanes) {
            _insertFlights(flights, arrivals);
          }
        });
      }
      _laneProgress.value = _frame / _framesBetweenMessages;
    });
  }

  _QuizFlight _newFlight() => (id: _nextId++, activity: _sample());

  void _insertFlights(List<_QuizFlight> flights, int arrivals) {
    final capacity = flights.length;
    final entering = List.generate(
      min(arrivals, capacity),
      (_) => _newFlight(),
    );
    // Advancing retained strips by one slot preserves their positions at the wrap.
    flights.insertAll(0, entering.reversed);
    flights.removeRange(capacity, flights.length);
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  List<_QuizActivity> _sampleBatch() =>
      List.generate(_laneDelays.length, (_) => _sample());

  _QuizActivity _sample() {
    final suffix = List.generate(
      6,
      (_) => _nameCharacters[_random.nextInt(_nameCharacters.length)],
    ).join();
    final stage = widget.stage;
    final config = widget.config;
    final apples = widget.applesCollected;
    final amount = switch (stage) {
      TPHomeStage.cash => config.moneyPrize(
        widget.dollarBalance,
        random: _random,
        useNextTierInGaps: true,
      ),
      TPHomeStage.withdrawal => config.rankMoneyPrize(
        widget.dollarBalance,
        random: _random,
      ),
      TPHomeStage.redApple when apples >= TPHomeProgress.redAppleGoal =>
        config.lastApplePrize(golden: false, random: _random),
      TPHomeStage.redApple =>
        apples <= 0
            ? config.firstApplePrize
            : config.applePrize(
                apples,
                random: _random,
                useNextTierInGaps: true,
              ),
      TPHomeStage.goldApple when apples >= TPHomeProgress.goldAppleGoal =>
        config.lastApplePrize(golden: true, random: _random),
      TPHomeStage.goldApple =>
        apples <= 0
            ? config.firstGoldPrize
            : config.goldPrize(
                apples,
                random: _random,
                useNextTierInGaps: true,
              ),
    };

    return (
      // Keep the first and last two characters of the generated player suffix.
      player: 'Player_${suffix[0]}***${suffix.substring(4)}',
      answers: 15 + _random.nextInt(36),
      reward: amount == null || amount <= 0
          ? null
          : _formatReward(stage, amount),
    );
  }

  String _formatReward(TPHomeStage stage, double amount) {
    final quantity = amount.toStringAsFixed(amount % 1 == 0 ? 0 : 2);
    final apple = amount == 1 ? 'apple' : 'apples';
    return switch (stage) {
      TPHomeStage.cash ||
      TPHomeStage.withdrawal => TPPaymentConfig.money(amount),
      TPHomeStage.redApple => '$quantity red $apple',
      TPHomeStage.goldApple => '$quantity golden $apple',
    };
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTimer();
    _laneProgress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          for (final (lane, delay) in _laneDelays.indexed) ...[
            if (lane > 0) const SizedBox(height: TPQuizPageBulletin._laneGap),
            Expanded(
              child: ClipRect(
                key: ValueKey('tp-quiz-bulletin-lane-$lane'),
                child: _buildLane(lane, delay, constraints.maxWidth),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _buildLane(int lane, double delay, double viewportWidth) {
    final stripWidth = min(viewportWidth, _stripWidth);
    if (_reduceMotion) {
      return Align(
        alignment: lane == 0 ? Alignment.centerLeft : Alignment.centerRight,
        child: SizedBox(
          width: stripWidth,
          height: double.infinity,
          child: _buildStrip(_staticActivities[lane]),
        ),
      );
    }

    final stride = stripWidth + _stripGap;
    // The delayed lane retains any strip that is still crossing the right edge.
    final capacity = ((viewportWidth + stripWidth) / stride + delay).ceil();
    final flights = _lanes[lane];
    while (flights.length < capacity) {
      flights.add(_newFlight());
    }
    if (flights.length > capacity) {
      flights.removeRange(capacity, flights.length);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (index, flight) in flights.indexed)
          Positioned(
            key: ValueKey(flight.id),
            left: 0,
            top: 0,
            bottom: 0,
            width: stripWidth,
            child: ValueListenableBuilder<double>(
              valueListenable: _laneProgress,
              child: _buildStrip(flight.activity),
              builder: (context, progress, child) => Transform.translate(
                key: ValueKey('tp-quiz-bulletin-flight-${flight.id}'),
                offset: Offset(
                  stride * (index + progress - delay) - stripWidth,
                  0,
                ),
                child: child,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStrip(_QuizActivity activity) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xDBF9FFA3),
        borderRadius: BorderRadius.all(Radius.circular(34)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: TPFitText(
          align: TextAlign.center,
          span: TextSpan(
            style: const TextStyle(fontSize: 12, color: Color(0xFF001500)),
            children: [
              const TextSpan(text: 'Sample · '),
              TextSpan(
                text: activity.player,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              TextSpan(text: ' got ${activity.answers} right'),
              if (activity.reward case final reward?) ...[
                const TextSpan(text: ' and earned '),
                TextSpan(
                  text: '$reward!',
                  style: const TextStyle(
                    color: Color(0xFF007E0B),
                    fontWeight: FontWeight.w800,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
