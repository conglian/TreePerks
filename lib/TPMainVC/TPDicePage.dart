import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spine_flutter/spine_flutter.dart'
    show RawBounds, SpineWidgetController;

import '../TPBase/TPMainTabViewport.dart';
import '../TPDialog/TPDialogs.dart';
import '../TPDialog/TPRewardDialogs.dart';
import '../TPTool/TPDiceProgress.dart';
import '../TPTool/TPGameProgress.dart';
import '../TPTool/TPHomeProgress.dart';
import '../TPTool/TPImg.dart';
import '../TPTool/TPLocalProvider.dart';
import '../TPTool/TPLogger.dart';
import '../TPTool/TPPaymentConfig.dart';
import '../TPTool/TPResponsive.dart';
import '../TPTool/TPSpineWidget.dart';
import '../TPTool/TPText.dart';
import 'TPDiceArtwork.dart';
import 'TPDicePlayfield.dart';
import 'TPHomePage.dart' show TPHomeBalance;

const _tpDiceAsset = 'assets/image/dice/tp_dice_';
const _tpDiceBrown = Color(0xFF491008);
const _counterOrigin = Offset(133, 527);
const _counterIconBounds = Rect.fromLTWH(4.5, 1.5, 36, 39);

enum _TPDicePhase { idle, flight, tumble, walking, returning, wheel }

class TPDicePage extends StatefulWidget {
  const TPDicePage({
    super.key,
    this.onQuiz,
    this.showGuideDie = false,
    this.isOnboarding = false,
    this.wheelBackdrop,
    this.onWheelReady,
    this.onWheelFinished,
    this.random,
  });

  final VoidCallback? onQuiz;
  final bool showGuideDie;
  final bool isOnboarding;
  final ValueNotifier<double>? wheelBackdrop;
  final Future<bool> Function()? onWheelReady;
  final VoidCallback? onWheelFinished;
  final math.Random? random;

  @override
  State<TPDicePage> createState() => _TPDicePageState();
}

class _TPDicePageState extends State<TPDicePage> with TickerProviderStateMixin {
  static const _boardTop = 136.0;
  static const _expandedWheel = Rect.fromLTWH(31, 208, 313, 313);
  static final _counterDie = _counterIconBounds.shift(_counterOrigin);
  static const _wheelSlices = TPDiceFortuneFace.segmentCount;

  late final _random = widget.random ?? math.Random();
  final _progress = TPDiceProgress.instance;
  final _local = TPLocalProvider.instance;
  final _scroll = ScrollController();
  final _wheelLink = LayerLink();
  TPGameProgress? _game;
  SpineWidgetController? _spine;
  _TPDicePhase _phase = _TPDicePhase.idle;
  bool _busy = false;
  bool _visible = false;
  bool _pendingWheelScheduled = false;
  Completer<void>? _returnToDice;
  int? _wheelSymbolsDuringRoll;
  TPDiceRoll? _activeRoll;
  var _counterFace = 1;
  double _finalTurns = 0;
  (TPHomeStage, double, double)? _offerState;
  List<double?> _tileOffers = List.filled(TPDiceProgress.tileCount, null);
  List<double?> _wheelOffers = List.filled(_wheelSlices, null);

  late final _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final _roll = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1470),
  );
  late final _walk = AnimationController(vsync: this);
  late final _wheelExpand = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  )..addListener(_syncBackdrop);
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3900),
  );
  late final _changes = Listenable.merge([
    _progress,
    _local,
    _flight,
    _roll,
    _walk,
    _wheelExpand,
    _spin,
  ]);

  double get _wheelReveal =>
      Curves.easeInOutCubic.transform(_wheelExpand.value);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await _progress.load();
      final game = await TPGameProgress.load();
      final preferences = await SharedPreferences.getInstance();
      if (!mounted) return;
      _local.restoreDollarBalance(preferences);
      _local.restoreTreeLevel(preferences);
      _local.restorePaymentSelection(preferences);
      setState(() => _game = game);
      _schedulePendingWheel();
    } catch (error) {
      ASLogger.instance.warning('Unable to load dice progress: $error');
    }
  }

  @override
  void didUpdateWidget(TPDicePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOnboarding != widget.isOnboarding) _schedulePendingWheel();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    if (_spine case final spine?) {
      if (_visible) {
        spine.resume();
      } else {
        spine.pause();
      }
    }
    if (_visible) _completeReturnToDice();
    _schedulePendingWheel();
  }

  void _completeReturnToDice() {
    final waiting = _returnToDice;
    _returnToDice = null;
    waiting?.complete();
  }

  void _syncBackdrop() => widget.wheelBackdrop?.value = _wheelReveal;

  void _schedulePendingWheel() {
    final game = _game;
    if (game == null ||
        _busy ||
        _pendingWheelScheduled ||
        !_visible ||
        widget.isOnboarding ||
        !game.hasEnoughWheelSymbols(_progress.wheelSymbols)) {
      return;
    }
    _pendingWheelScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingWheelScheduled = false;
      if (mounted &&
          _visible &&
          !_busy &&
          !widget.isOnboarding &&
          ModalRoute.isCurrentOf(context) == true) {
        unawaited(_throwDice());
      }
    });
  }

  void _updateOffers(TPGameProgress game, TPHomeStage stage) {
    final state = (stage, _local.tp_dolas_number, _local.tp_pig_level_index);
    if (_offerState == state) return;
    _offerState = state;
    _tileOffers = List.generate(
      TPDiceProgress.tileCount,
      (index) => TPDiceProgress.wheelTiles.contains(index)
          ? null
          : TPHomeProgress.offer(game, stage),
    );
    _wheelOffers = List.generate(
      _wheelSlices,
      (_) => TPHomeProgress.offer(game, stage),
    );
  }

  Future<void> _animate(
    AnimationController controller, {
    bool reverse = false,
  }) async {
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.value = reverse ? 0 : 1;
    } else if (reverse) {
      await controller.reverse().orCancel;
    } else {
      await controller.forward(from: 0).orCancel;
    }
  }

  Future<void> _throwDice() async {
    final game = _game;
    if (game == null || _busy || !_visible || widget.isOnboarding) return;
    final stage = TPHomeStage.current(_local);
    _updateOffers(game, stage);
    var retryWheel = false;
    setState(() => _busy = true);
    try {
      if (game.hasEnoughWheelSymbols(_progress.wheelSymbols)) {
        retryWheel = await _playWheel(game, stage);
        return;
      }
      if (_progress.throwsLeft == 0) {
        final openQuiz = await TPDialogs.showDiceUnavailable(
          context,
          wheelAnchor: (link: _wheelLink, size: TPDiceBoard.wheelBounds.size),
        );
        if (mounted && openQuiz == true) widget.onQuiz?.call();
        return;
      }
      final previousSymbols = _progress.wheelSymbols;
      final roll = await _progress.roll(game.wheelSymbolCount, random: _random);
      if (!mounted || roll == null) return;
      setState(() {
        _activeRoll = roll;
        _wheelSymbolsDuringRoll = previousSymbols;
        _flight.value = 0;
        _phase = _TPDicePhase.flight;
      });
      await _animate(_flight);
      if (!mounted) return;

      if (!MediaQuery.disableAnimationsOf(context) &&
          !kIsWeb &&
          Platform.isAndroid) {
        _spine = SpineWidgetController();
        if (!_visible) _spine!.pause();
      }
      setState(() {
        _roll.value = 0;
        _phase = _TPDicePhase.tumble;
      });
      await _animate(_roll);
      if (!mounted) return;
      _spine?.pause();
      _spine = null;

      _walk.duration = Duration(milliseconds: 220 + 185 * roll.face);
      setState(() {
        _walk.value = 0;
        _phase = _TPDicePhase.walking;
      });
      await _animate(_walk);
      if (!mounted) return;
      setState(() {
        _wheelSymbolsDuringRoll = null;
        _flight.value = 0;
        _phase = _TPDicePhase.returning;
      });
      await _animate(_flight);
      if (!mounted) return;
      setState(() {
        _counterFace = roll.face;
        _phase = _TPDicePhase.idle;
      });
      // A throw can settle offstage when reduced motion skips its animations.
      if (!_visible) await (_returnToDice ??= Completer<void>()).future;
      if (!mounted) return;

      if (game.hasEnoughWheelSymbols(_progress.wheelSymbols)) {
        retryWheel = await _playWheel(game, stage);
      } else if (_visible &&
          !TPDiceProgress.wheelTiles.contains(roll.destination)) {
        final prize = _tileOffers[roll.destination];
        if (prize == null) return;
        final approved = await TPDialogs.showDiceTileReward(
          context,
          stage: stage,
          prize: prize,
        );
        if (approved == true) {
          final reward = await TPHomeProgress.settleReward(stage, prize);
          if (stage == TPHomeStage.cash && reward != null) {
            await _showEarnings(stage, reward.displayAmount);
          }
          _offerState = null;
        }
      }
    } on TickerCanceled {
      // 已写入本地的棋盘进度在页面重建时恢复。
    } catch (error) {
      ASLogger.instance.warning('Unable to settle the dice roll: $error');
    } finally {
      if (mounted) {
        _spine?.pause();
        _spine = null;
        _wheelExpand.value = 0;
        setState(() {
          _busy = false;
          _phase = _TPDicePhase.idle;
          _activeRoll = null;
          _wheelSymbolsDuringRoll = null;
        });
        if (retryWheel) _schedulePendingWheel();
      }
    }
  }

  Future<bool> _showFirstWheelIntro(TPHomeStage stage) async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted || !_visible) return false;
    if (preferences.getBool(TPDiceProgress.wheelIntroSeenKey) == true) {
      return true;
    }
    final completed = await TPDialogs.showFirstDiceWheel(
      context,
      wheel: TPDiceFortuneFace(
        rewardLabels: _rewardLabels(stage, _wheelOffers),
        rewardAsset: _rewardAsset(stage),
        turns: 0,
      ),
    );
    if (completed != true) return false;
    await preferences.setBool(TPDiceProgress.wheelIntroSeenKey, true);
    return mounted && _visible;
  }

  Future<bool> _playWheel(TPGameProgress game, TPHomeStage stage) async {
    final scrollOffset = _scroll.hasClients ? _scroll.offset : 0.0;
    final guide = widget.onWheelReady;
    if (guide != null) {
      await _moveScroll(0);
      if (!mounted || !_visible || !await guide()) return false;
    }
    if (!mounted || !_visible) return false;
    final ready = await _showFirstWheelIntro(stage);
    if (!ready || !mounted || !_visible) return false;
    final segment = _random.nextInt(_wheelSlices);
    _finalTurns = 5 + ((_wheelSlices - segment) % _wheelSlices) / _wheelSlices;
    _spin.value = 0;
    setState(() => _phase = _TPDicePhase.wheel);
    await Future.wait([_animate(_wheelExpand), _moveScroll(0)]);
    if (!mounted) return false;
    await _animate(_spin);

    final prize = _wheelOffers[segment];
    final threshold = game.wheelSymbolCount;
    double? displayAmount;
    if (prize != null) {
      await _progress.settleWheel(threshold, (key, record) async {
        final reward = await TPHomeProgress.settleReward(
          stage,
          prize,
          diceWheelRecord: MapEntry(key, record),
        );
        displayAmount = reward?.displayAmount;
        return reward != null;
      });
    }
    final result = displayAmount;
    final retryWheel = result == null && TPHomeStage.current(_local) != stage;
    if (result != null) {
      await _showEarnings(stage, result);
    } else if (!retryWheel) {
      await _progress.finishWheel(threshold);
    }
    if (!mounted) return false;
    await Future.wait([
      _animate(_wheelExpand, reverse: true),
      _moveScroll(scrollOffset),
    ]);
    _offerState = null;
    if (mounted && !retryWheel) widget.onWheelFinished?.call();
    return retryWheel;
  }

  Future<void> _moveScroll(double offset) async {
    if (!_scroll.hasClients) return;
    final target = offset.clamp(0.0, _scroll.position.maxScrollExtent);
    if (_scroll.offset == target) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      await _scroll.animateTo(
        target,
        duration: _wheelExpand.duration!,
        curve: Curves.easeInOutCubic,
      );
    }
  }

  Future<void> _showEarnings(TPHomeStage stage, double amount) async {
    if (!mounted || !_visible) return;
    await TPDialogs.showHomeEarnings(
      context,
      stage: stage,
      amount: amount,
      paymentIndex: _local.tp_account_seled_index,
      balanceCard: TPHomeBalance(
        onCash: null,
        progress: const AlwaysStoppedAnimation<double>(1),
        rewardStage: stage,
        startingBalance: stage == TPHomeStage.cash
            ? _local.tp_dolas_number - amount
            : null,
        rollMilliseconds: TPEarningsAnimation.balanceRollMilliseconds,
      ),
      tree: const SizedBox.shrink(),
    );
  }

  Widget? _flyingDie(Rect wheel) {
    final raisedDie = Rect.fromCenter(
      center: wheel.center,
      width: 123,
      height: 132,
    );
    if (_phase == _TPDicePhase.flight) {
      final flight = const Interval(
        0,
        .64,
        curve: Curves.easeOutQuad,
      ).transform(_flight.value);
      final growth = const Interval(
        .64,
        1,
        curve: Curves.easeOutBack,
      ).transform(_flight.value);
      final center = Offset.lerp(_counterDie.center, wheel.center, flight)!;
      final size = Size.lerp(_counterDie.size, raisedDie.size, growth)!;
      final landing = Rect.fromCenter(
        center: center,
        width: size.width,
        height: size.height,
      );
      return Positioned.fromRect(
        key: const ValueKey('tp-dice-flight'),
        rect: landing,
        child: Transform.rotate(
          angle: -.25 * math.sin(math.pi * flight),
          child: TPDiceArtwork(face: _counterFace),
        ),
      );
    }
    if (_phase == _TPDicePhase.tumble) {
      return Positioned.fromRect(
        key: const ValueKey('tp-dice-tumble'),
        rect: raisedDie,
        child: _TPDiceRollingDie(animation: _roll, spine: _spine),
      );
    }
    final roll = _activeRoll;
    final returning = _phase == _TPDicePhase.returning;
    if (roll != null && (_phase == _TPDicePhase.walking || returning)) {
      return Positioned.fromRect(
        key: returning ? const ValueKey('tp-dice-return') : null,
        rect: returning
            ? Rect.lerp(
                raisedDie,
                _counterDie,
                Curves.easeInOutCubic.transform(_flight.value),
              )!
            : raisedDie,
        child: Semantics(
          label: 'Rolled ${roll.face}',
          child: TPDiceArtwork(
            key: const ValueKey('tp-dice-roll-result'),
            face: roll.face,
          ),
        ),
      );
    }
    return null;
  }

  int get _highlight {
    final roll = _activeRoll;
    if (roll == null ||
        _phase == _TPDicePhase.idle ||
        _phase == _TPDicePhase.returning ||
        _phase == _TPDicePhase.wheel) {
      return _progress.position;
    }
    final step = _phase == _TPDicePhase.walking
        ? (Curves.easeOutQuad.transform(_walk.value) * (roll.face + 1))
              .floor()
              .clamp(0, roll.face)
        : 0;
    return (roll.position + step) % TPDiceProgress.tileCount;
  }

  @override
  void dispose() {
    _completeReturnToDice();
    _spine?.pause();
    _scroll.dispose();
    _flight.dispose();
    _roll.dispose();
    _walk.dispose();
    _wheelExpand.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _changes,
    builder: (context, _) {
      final game = _game;
      final stage = _busy
          ? _offerState?.$1 ?? TPHomeStage.current(_local)
          : TPHomeStage.current(_local);
      if (!_busy && game != null) _updateOffers(game, stage);
      final reveal = _wheelReveal;
      final showingWheel = _phase == _TPDicePhase.wheel;
      final slot = TPDiceBoard.wheelBounds.shift(const Offset(0, _boardTop));
      final rewardAsset = _rewardAsset(stage);
      final wheelLabels = _rewardLabels(stage, _wheelOffers);
      final flyingDie = _flyingDie(slot);
      final content = TPMainTabViewport(
        controller: _scroll,
        scrollKey: const PageStorageKey('tp-dice-scroll'),
        child: SizedBox(
          height: 713,
          child: Stack(
            children: [
              if (reveal < 1)
                Opacity(
                  opacity: 1 - reveal,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned(
                        top: 53,
                        left: 8,
                        width: 359,
                        height: 80,
                        child: Semantics(
                          header: true,
                          image: true,
                          label: 'Lucky dice',
                          child: const TPImg(name: '${_tpDiceAsset}title.png'),
                        ),
                      ),
                      Positioned(
                        top: 141,
                        left: 36,
                        width: 303,
                        height: 37,
                        child: _TPDiceOffer(text: _stageHeading(stage)),
                      ),
                      Positioned(
                        top: _boardTop,
                        left: 0,
                        width: 375,
                        height: 432,
                        child: TPDiceBoard(
                          highlight: _highlight,
                          wheelTiles: TPDiceProgress.wheelTiles,
                          rewardLabels: _rewardLabels(
                            stage,
                            _tileOffers,
                            wheelTiles: TPDiceProgress.wheelTiles,
                          ),
                          rewardAsset: rewardAsset,
                          wheelRewardLabels: wheelLabels,
                          wheelSymbols:
                              _wheelSymbolsDuringRoll ?? _progress.wheelSymbols,
                          wheelThreshold: game?.wheelSymbolCount ?? 3,
                          showWheel: !showingWheel && !widget.showGuideDie,
                          wheelLink: _wheelLink,
                          rollingDie: widget.showGuideDie
                              ? const Center(
                                  child: TPImg(
                                    name: '${_tpDiceAsset}roll_die.png',
                                    width: 123,
                                    height: 132,
                                    fit: BoxFit.contain,
                                  ),
                                )
                              : null,
                        ),
                      ),
                      Positioned(
                        top: _counterOrigin.dy,
                        left: _counterOrigin.dx,
                        width: 104,
                        height: 48,
                        child: _TPDiceThrowCount(
                          count: _progress.throwsLeft,
                          face: flyingDie == null ? _counterFace : null,
                        ),
                      ),
                      Positioned(
                        top: 576,
                        left: 78,
                        width: 219,
                        height: 73,
                        child: _TPDiceThrowButton(
                          onTap: _busy || game == null || widget.isOnboarding
                              ? null
                              : () => unawaited(_throwDice()),
                          title: 'Throw',
                        ),
                      ),
                      Positioned(
                        top: 654,
                        left: 20,
                        right: 20,
                        height: 30,
                        child: TPFitText(
                          align: TextAlign.center,
                          span: TextSpan(
                            text: _stageFooter(stage),
                            style: const TextStyle(
                              color: _tpDiceBrown,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      ?flyingDie,
                    ],
                  ),
                ),
              if (showingWheel) ...[
                Positioned(
                  top: 43,
                  left: 14,
                  width: 348,
                  height: 152,
                  child: Opacity(
                    opacity: reveal,
                    child: const TPDiceFortuneTitle(),
                  ),
                ),
                Positioned.fromRect(
                  rect: Rect.lerp(slot, _expandedWheel, reveal)!,
                  child: TPDiceFortuneFace(
                    key: const ValueKey('tp-dice-expanded-wheel'),
                    rewardLabels: wheelLabels,
                    rewardAsset: rewardAsset,
                    turns:
                        _finalTurns *
                        Curves.easeOutQuart.transform(_spin.value),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
      if (widget.wheelBackdrop != null || reveal == 0) return content;
      return Stack(
        fit: StackFit.expand,
        children: [
          Opacity(opacity: reveal, child: const TPDiceFortuneBackdrop()),
          content,
        ],
      );
    },
  );

  String _rewardAsset(TPHomeStage stage) =>
      TPHomeProgress.appleAsset(stage) ??
      (stage == TPHomeStage.withdrawal
          ? TPHomeProgress.appleAsset(TPHomeStage.redApple)!
          : '${_tpDiceAsset}tile_money.png');

  List<String?> _rewardLabels(
    TPHomeStage stage,
    List<double?> offers, {
    Set<int> wheelTiles = const {},
  }) {
    final unavailableLabel = _game != null && stage != TPHomeStage.cash
        ? '0'
        : null;
    return [
      for (final (index, prize) in offers.indexed)
        if (wheelTiles.contains(index))
          null
        else if (prize != null)
          TPHomeProgress.rewardLabel(stage, prize)
        else
          unavailableLabel,
    ];
  }

  String _stageHeading(TPHomeStage stage) => switch (stage) {
    TPHomeStage.cash =>
      '${TPPaymentConfig.payment(_local.tp_account_seled_index)} withdrawal goal ${TPPaymentConfig.money(TPPaymentConfig.firstWithdrawalAmount, decimals: 0)}',
    TPHomeStage.redApple =>
      'Red Apple Tree  ${_number(_local.tp_pig_level_index)} / ${TPHomeProgress.redAppleGoal}',
    TPHomeStage.goldApple =>
      'Golden Apple Tree  ${_number(_local.tp_pig_level_index)} / ${TPHomeProgress.goldAppleGoal}',
    TPHomeStage.withdrawal => 'Withdrawal in progress',
  };

  String _stageFooter(TPHomeStage stage) {
    final remaining = TPHomeProgress.remaining(stage, _local);
    return switch (stage) {
      TPHomeStage.cash =>
        'Just ${TPPaymentConfig.money(math.max(0, TPPaymentConfig.firstWithdrawalAmount - _local.tp_dolas_number))} to ${TPPaymentConfig.payment(_local.tp_account_seled_index)} withdrawal',
      TPHomeStage.redApple =>
        remaining == 0
            ? 'Red apple collection complete'
            : 'Collect ${_number(remaining)} more red apples',
      TPHomeStage.goldApple =>
        remaining == 0
            ? 'Golden apple collection complete'
            : 'Collect ${_number(remaining)} more golden apples',
      TPHomeStage.withdrawal => 'Check your withdrawal status in Cash',
    };
  }

  String _number(double amount) =>
      amount.toStringAsFixed(amount % 1 == 0 ? 0 : 2);
}

class TPDiceBackdrop extends StatelessWidget {
  const TPDiceBackdrop({super.key, this.wheelBackdrop});

  final ValueListenable<double>? wheelBackdrop;

  @override
  Widget build(BuildContext context) {
    const dice = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF473BD6), Color(0xFFFFC7B1), Colors.white],
          stops: [0, .4, .94],
        ),
      ),
      child: TPMainTabBackdrop(
        backgroundColor: Colors.transparent,
        child: _TPDiceBackdropArt(),
      ),
    );
    final reveal = wheelBackdrop;
    if (reveal == null) return dice;
    return ValueListenableBuilder<double>(
      valueListenable: reveal,
      child: dice,
      builder: (context, value, backdrop) => Stack(
        fit: StackFit.expand,
        children: [
          backdrop!,
          if (value > 0)
            Opacity(opacity: value, child: const TPDiceFortuneBackdrop()),
        ],
      ),
    );
  }
}

class _TPDiceBackdropArt extends StatelessWidget {
  const _TPDiceBackdropArt();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          const TPImg(name: '${_tpDiceAsset}sky.png'),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: constraints.maxWidth * 156 / 375,
            child: const TPImg(name: '${_tpDiceAsset}footer_money.png'),
          ),
        ],
      ),
    );
  }
}

class _TPDiceOffer extends StatelessWidget {
  const _TPDiceOffer({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFAEFDC),
        border: Border.all(color: const Color(0xFFFBF6B5), width: 2),
        borderRadius: BorderRadius.circular(70),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: TPFitText(
          align: TextAlign.center,
          span: TextSpan(
            text: text,
            style: const TextStyle(
              color: _tpDiceBrown,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _TPDiceThrowCount extends StatelessWidget {
  const _TPDiceThrowCount({required this.count, required this.face});

  final int count;
  final int? face;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          top: 4,
          left: 6,
          width: 98,
          height: 32,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFFFED269),
              border: Border.all(color: const Color(0xFFFFF948), width: 2),
              borderRadius: BorderRadius.circular(56),
            ),
          ),
        ),
        if (face case final face?)
          Positioned.fromRect(
            rect: _counterIconBounds,
            child: TPDiceArtwork(
              key: const ValueKey('tp-dice-counter-die'),
              face: face,
            ),
          ),
        Positioned(
          top: 4,
          left: 49,
          width: 26,
          height: 32,
          child: TPText(
            text: '$count',
            size: 20,
            color: const Color(0xFF5B1606),
            weight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _TPDiceThrowButton extends StatelessWidget {
  const _TPDiceThrowButton({required this.onTap, required this.title});

  final VoidCallback? onTap;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: const ValueKey('tp-dice-throw'),
        borderRadius: BorderRadius.circular(36),
        onTap: onTap,
        child: Stack(
          children: [
            const Positioned.fill(
              child: TPImg(name: '${_tpDiceAsset}button.png'),
            ),
            Positioned(
              left: 12,
              right: 12,
              top: 12,
              height: 38,
              child: TPFitText(
                align: TextAlign.center,
                span: TextSpan(
                  text: title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TPDiceRollingDie extends StatelessWidget {
  const _TPDiceRollingDie({required this.animation, required this.spine});

  static const _spinePath = 'assets/spine/touz';
  static final _bounds = RawBounds(-355, -355, 725, 802);

  final Animation<double> animation;
  final SpineWidgetController? spine;

  @override
  Widget build(BuildContext context) {
    final placeholder = AnimatedBuilder(
      animation: animation,
      child: const TPImg(
        name: '${_tpDiceAsset}roll_die.png',
        width: 123,
        height: 132,
      ),
      builder: (context, child) {
        final time = animation.value;
        final turn = Curves.easeOutQuad.transform(time) * math.pi * 8;
        return Center(
          child: Transform.rotate(
            angle: math.sin(turn) * .52 * (1 - time),
            child: child,
          ),
        );
      },
    );
    final controller = spine;
    return controller == null
        ? placeholder
        : TPSpineWidget.fromAsset(
            '$_spinePath/skeleton.atlas.txt',
            '$_spinePath/skeleton.skel.bytes',
            controller,
            boundsProvider: _bounds,
            placeholder: placeholder,
            onLoaded: (drawable) {
              final track = drawable.animationState.setAnimationByName(
                0,
                'animation',
                false,
              );
              track.setTimeScale(.72);
              drawable.update(0);
            },
          );
  }
}
