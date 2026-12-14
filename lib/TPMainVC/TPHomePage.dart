import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show MatrixUtils, RenderAbstractViewport;
import 'package:shared_preferences/shared_preferences.dart';

import '../TPDialog/TPAccountDialogs.dart';
import '../TPDialog/TPDialogWidgets.dart' show TPAdBadge;
import '../TPDialog/TPDialogs.dart';
import '../TPDialog/TPRewardDialogs.dart';
import '../TPTool/TPDailyCheckIn.dart';
import '../TPTool/TPDollarBalance.dart';
import '../TPTool/TPGameProgress.dart';
import '../TPTool/TPHomeProgress.dart';
import '../TPTool/TPImg.dart';
import '../TPTool/TPInitSdk.dart';
import '../TPTool/TPLocalProvider.dart';
import '../TPTool/TPLogger.dart';
import '../TPTool/TPPaymentConfig.dart';
import '../TPTool/TPRankData.dart';
import '../TPTool/TPResponsive.dart';
import '../TPTool/TPStrokeText.dart';
import '../TPTool/TPText.dart';
import 'TPHomeTree.dart';

const _tpHomeIntroMilliseconds = 2700;
const _tpHomeBreathingMilliseconds = 2400;

enum _TPBirdPhase { waiting, due, arriving, landed, collecting }

class TPHomePage extends StatefulWidget {
  const TPHomePage({
    super.key,
    this.onDice,
    this.onQuiz,
    this.onCash,
    this.showTree = true,
    this.isOnboarding = false,
    this.autoCheckIn = false,
  });

  final VoidCallback? onDice;
  final VoidCallback? onQuiz;
  final VoidCallback? onCash;
  final bool showTree;
  final bool isOnboarding;
  final bool autoCheckIn;

  static const backgroundColor = Color(0xFFF4F5F9);

  @override
  State<TPHomePage> createState() => _TPHomePageState();
}

class _TPHomePageState extends State<TPHomePage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _rankSchedule = TPDailyRankRefresher(onRefresh: _loadRank);
  TPRankStealSchedule? _rankSteals;
  final _local = TPLocalProvider.instance;
  final _balanceCardKey = GlobalKey();
  final _random = math.Random();
  SharedPreferences? _preferences;
  TPGameProgress? _game;
  TPDailyCheckIn? _checkIn;
  Timer? _clock;
  Timer? _birdTimer;
  DateTime? _bubbleReadyAt;
  (TPHomeStage, double, double)? _offerState;
  List<double?> _offers = const [null, null, null];
  double? _rankOfferBalance;
  final _rankDollarOffers = <TPUserData, double>{};
  int _birdsCollected = 0;
  _TPBirdPhase _birdPhase = _TPBirdPhase.waiting;
  double _chestShakeOrigin = 0;
  bool _visible = false;
  bool _foreground = true;
  int _foregroundGeneration = 0;
  bool _rewardInProgress = false;
  bool _dailyPromptChecked = false;

  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _tpHomeIntroMilliseconds),
  );
  late final _breathing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _tpHomeBreathingMilliseconds),
  );
  late final AnimationController _birdFlight =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1450),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            _birdPhase == _TPBirdPhase.arriving) {
          setState(() => _birdPhase = _TPBirdPhase.landed);
        }
      });
  late final _birdCollection = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 580),
  );
  int get _birdGoal =>
      _game?.birdChestCount ?? TPGameProgress.defaultBirdChestCount;
  bool get _birdChestReady => _birdsCollected >= _birdGoal;
  late final _balanceProgress = _intro.drive(
    CurveTween(
      curve: const Interval(
        240 / _tpHomeIntroMilliseconds,
        1128 / _tpHomeIntroMilliseconds,
        curve: Curves.easeOutCubic,
      ),
    ),
  );
  late final _rewardProgress = _intro.drive(
    CurveTween(
      curve: const Interval(
        300 / _tpHomeIntroMilliseconds,
        1200 / _tpHomeIntroMilliseconds,
        curve: Curves.easeOutCubic,
      ),
    ),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rankSchedule.start();
    unawaited(_restoreGameplay());
  }

  @override
  void didUpdateWidget(TPHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOnboarding != widget.isOnboarding) _syncClock();
    if (oldWidget.autoCheckIn != widget.autoCheckIn) _maybeShowDailyCheckIn();
  }

  Future<void> _restoreGameplay() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final game = await TPGameProgress.load();
      if (!mounted) return;
      await TPHomeProgress.restorePendingClaim(preferences);
      final now = DateTime.now();
      final saved = preferences.getInt(TPHomeProgress.timedBubbleReadyKey);
      final readyAt = saved == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(saved);
      if (!mounted) return;
      _local.restoreDollarBalance(preferences);
      _local.restoreTreeLevel(preferences);
      _local.restorePaymentSelection(preferences);
      setState(() {
        _preferences = preferences;
        _game = game;
        _bubbleReadyAt = readyAt;
        _birdsCollected =
            (preferences.getInt(TPHomeProgress.birdsCollectedKey) ?? 0).clamp(
              0,
              game.birdChestCount,
            );
        if (_birdChestReady) _chestShakeOrigin = _breathing.value;
        _checkIn = TPDailyCheckIn.read(preferences, now);
      });
      _syncClock();
      _maybeShowDailyCheckIn();
    } catch (error) {
      ASLogger.instance.warning('Unable to load home progress: $error');
    }
  }

  void _syncClock() {
    if (_game == null || widget.isOnboarding || !_foreground) {
      _clock?.cancel();
      _clock = null;
      return;
    }
    _ensureBubbleDeadline();
    TPSDKHelpers().prepareHomeAds();
    if (_clock == null) {
      var lastTick = 0;
      _clock = Timer.periodic(const Duration(seconds: 1), (timer) {
        _rankSteals?.advance(timer.tick - lastTick);
        lastTick = timer.tick;
        _tick();
      });
    }
    _syncBird();
  }

  void _tick() {
    final preferences = _preferences;
    if (preferences == null) return;
    setState(() {
      _ensureBubbleDeadline();
      _checkIn = TPDailyCheckIn.read(preferences, DateTime.now());
    });
  }

  /// 每轮只启动一次计时，金鸟落地后等待用户点击。
  void _syncBird() {
    final game = _game;
    if (game == null ||
        widget.isOnboarding ||
        !_visible ||
        !_foreground ||
        _birdChestReady) {
      return;
    }
    if (_birdPhase == _TPBirdPhase.waiting) {
      _birdTimer ??= Timer(game.birdInterval, () {
        _birdTimer = null;
        _birdPhase = _TPBirdPhase.due;
        _syncBird();
      });
    } else if (_birdPhase == _TPBirdPhase.due) {
      setState(() => _birdPhase = _TPBirdPhase.arriving);
      if (MediaQuery.disableAnimationsOf(context)) {
        _birdFlight.value = 0;
        _birdFlight.value = 1;
      } else {
        _birdFlight.forward(from: 0);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground && !foreground) {
      _foregroundGeneration++;
      _rankSteals?.checkpoint();
    }
    _foreground = foreground;
    if (_foreground && _game != null) _tick();
    _syncClock();
  }

  Duration get _bubbleWaiting {
    final readyAt = _bubbleReadyAt;
    if (readyAt == null) return _game?.bubbleInterval ?? Duration.zero;
    final waiting = readyAt.difference(DateTime.now());
    return waiting.isNegative ? Duration.zero : waiting;
  }

  /// 首次真正进入首页时才开始计时，并修正超过当前配置的旧截止时间。
  void _ensureBubbleDeadline() {
    final game = _game;
    final preferences = _preferences;
    if (game == null ||
        preferences == null ||
        widget.isOnboarding ||
        !_foreground ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    final latest = DateTime.now().add(game.bubbleInterval);
    final current = _bubbleReadyAt;
    if (current == null || current.isAfter(latest)) {
      unawaited(_saveBubbleDeadline(preferences, latest));
    }
  }

  Future<void> _saveBubbleDeadline(
    SharedPreferences preferences,
    DateTime deadline,
  ) async {
    final previous = _bubbleReadyAt;
    _bubbleReadyAt = deadline;
    try {
      if (!await preferences.setInt(
        TPHomeProgress.timedBubbleReadyKey,
        deadline.millisecondsSinceEpoch,
      )) {
        throw StateError('Unable to save the timed bubble deadline');
      }
    } catch (error) {
      ASLogger.instance.warning(
        'Unable to set the timed bubble countdown: $error',
      );
      if (mounted && identical(_bubbleReadyAt, deadline)) {
        setState(() => _bubbleReadyAt = previous);
      }
    }
  }

  void _updateOffers(TPHomeStage stage) {
    final config = _game;
    if (config == null) return;
    final state = (stage, _local.tp_dolas_number, _local.tp_pig_level_index);
    if (state == _offerState) return;
    _offerState = state;
    _offers = List.generate(3, (_) => TPHomeProgress.offer(config, stage));
  }

  Future<void> _claimBubble(
    TPHomeStage stage,
    double prize, {
    required bool timed,
  }) async {
    if (widget.isOnboarding || _rewardInProgress) return;
    if (stage != TPHomeStage.current(_local)) return;
    if (timed && _bubbleWaiting > Duration.zero) return;
    _rewardInProgress = true;
    final usesAppleOffer = !timed && TPHomeProgress.isRedAppleAtCap(stage);
    try {
      if (!timed) {
        final approved = usesAppleOffer
            ? await TPDialogs.showAppleRewardOffer(
                context,
                stage: stage,
                amount: prize,
                onAdLimit: widget.onDice,
              )
            : await TPDialogs.playRewardAd(context, onAdLimit: widget.onDice);
        if (approved != true) return;
      }
      final settlement = await TPHomeProgress.settleReward(
        stage,
        prize,
        restartBubbleAfter: timed ? _game!.bubbleInterval : null,
      );
      if (!mounted || settlement == null) return;
      if (timed) {
        final deadline = _preferences?.getInt(
          TPHomeProgress.timedBubbleReadyKey,
        );
        if (deadline != null) {
          _bubbleReadyAt = DateTime.fromMillisecondsSinceEpoch(deadline);
        }
      }
      setState(() => _offerState = null);
      final foregroundGeneration = _foregroundGeneration;
      if (!usesAppleOffer) {
        await _showEarnings(
          stage,
          settlement.displayAmount,
          rewardAdCompleted: !timed,
        );
      }
      if (timed &&
          !stage.isApple &&
          mounted &&
          _foreground &&
          _foregroundGeneration == foregroundGeneration) {
        // 领取已持久化。动效结束后展示一轮完整的倒计时。
        final deadline = DateTime.now().add(_game!.bubbleInterval);
        setState(() => unawaited(_saveBubbleDeadline(_preferences!, deadline)));
      }
    } catch (error) {
      ASLogger.instance.warning('Unable to claim the home reward: $error');
    } finally {
      _rewardInProgress = false;
    }
  }

  Future<void> _showEarnings(
    TPHomeStage stage,
    double amount, {
    TPHomeStage? treeStage,
    bool rewardAdCompleted = false,
  }) => TPDialogs.showHomeEarnings(
    context,
    stage: stage,
    amount: amount,
    rewardAdCompleted: rewardAdCompleted,
    paymentIndex: _local.tp_account_seled_index,
    balanceBounds: _visibleBalanceBounds(),
    balanceCard: TPHomeBalance(
      onCash: null,
      progress: const AlwaysStoppedAnimation<double>(1),
      rewardStage: stage,
      startingBalance: stage == TPHomeStage.cash
          ? _local.tp_dolas_number - amount
          : null,
      rollMilliseconds: TPEarningsAnimation.balanceRollMilliseconds,
    ),
    tree: widget.showTree
        ? TPHomeTree.poster(treeStage ?? stage)
        : const SizedBox.shrink(),
  );

  /// 在弹窗所在的 Overlay 坐标系中获取首页余额卡的位置。
  Rect? _visibleBalanceBounds() {
    final card = _balanceCardKey.currentContext?.findRenderObject();
    final overlay = Navigator.of(
      context,
      rootNavigator: true,
    ).overlay?.context.findRenderObject();
    if (card is! RenderBox || !card.hasSize || overlay is! RenderBox) {
      return null;
    }
    final bounds = MatrixUtils.transformRect(
      card.getTransformTo(overlay),
      Offset.zero & card.size,
    );
    if (!bounds.isFinite || bounds.isEmpty) return null;
    final RenderObject? viewport = RenderAbstractViewport.maybeOf(card);
    if (viewport is RenderBox && viewport.hasSize) {
      final visible = MatrixUtils.transformRect(
        viewport.getTransformTo(overlay),
        Offset.zero & viewport.size,
      );
      if (bounds.top < visible.top || bounds.bottom > visible.bottom) {
        return null;
      }
    }
    return bounds;
  }

  Future<void> _collectBird() async {
    final preferences = _preferences;
    if (preferences == null ||
        widget.isOnboarding ||
        _birdChestReady ||
        _birdPhase != _TPBirdPhase.landed ||
        _rewardInProgress) {
      return;
    }
    _rewardInProgress = true;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    _birdCollection.reset();
    setState(() => _birdPhase = _TPBirdPhase.collecting);
    try {
      final count = _birdsCollected + 1;
      if (!await preferences.setInt(TPHomeProgress.birdsCollectedKey, count)) {
        throw StateError('Unable to save the golden bird count');
      }
      if (!mounted) return;
      if (!reduceMotion) await _birdCollection.forward().orCancel;
      if (!mounted) return;
      setState(() {
        _birdsCollected = count;
        _birdPhase = _TPBirdPhase.waiting;
        if (_birdChestReady) _chestShakeOrigin = _breathing.value;
      });
      _syncBird();
    } on TickerCanceled {
      // 页面离开时，已保存的收集次数会在下次进入时恢复。
    } catch (error) {
      ASLogger.instance.warning('Unable to collect the golden bird: $error');
      if (mounted) setState(() => _birdPhase = _TPBirdPhase.landed);
    } finally {
      _rewardInProgress = false;
    }
  }

  Future<void> _claimBirdChest() async {
    final game = _game;
    final preferences = _preferences;
    if (game == null ||
        preferences == null ||
        widget.isOnboarding ||
        !_birdChestReady ||
        _rewardInProgress) {
      return;
    }
    final stage = TPHomeStage.current(_local);
    final prize = TPHomeProgress.offer(game, stage);
    if (prize == null) return;
    _rewardInProgress = true;
    try {
      final settlement = await TPHomeProgress.settleReward(
        stage,
        prize,
        birdChestCount: _birdGoal,
      );
      if (!mounted) return;
      setState(() {
        _birdsCollected =
            (preferences.getInt(TPHomeProgress.birdsCollectedKey) ?? 0).clamp(
              0,
              _birdGoal,
            );
        if (settlement != null) _offerState = null;
      });
      _syncBird();
      if (settlement != null) {
        await _showEarnings(stage, settlement.displayAmount);
      }
    } catch (error) {
      ASLogger.instance.warning(
        'Unable to claim the golden bird chest: $error',
      );
    } finally {
      _rewardInProgress = false;
    }
  }

  void _maybeShowDailyCheckIn() {
    final preferences = _preferences;
    if (!widget.autoCheckIn ||
        widget.isOnboarding ||
        _dailyPromptChecked ||
        _checkIn == null ||
        !_visible ||
        preferences == null ||
        !TPDailyCheckIn.hasStarted(preferences)) {
      return;
    }
    _dailyPromptChecked = true;
    if (_checkIn!.claimedToday) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _visible) unawaited(_showDailyCheckIn());
    });
  }

  bool get _canCheckIn => _checkIn != null && !widget.isOnboarding;

  Future<void> _showDailyCheckIn() async {
    final preferences = _preferences;
    final game = _game;
    if (preferences == null ||
        game == null ||
        !_canCheckIn ||
        _rewardInProgress ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final checkIn = TPDailyCheckIn.read(preferences, DateTime.now());
    Future<bool>? pendingClaim;
    ({TPHomeStage stage, double amount})? reward;
    Future<bool> claim() async {
      try {
        final now = DateTime.now();
        final day = TPDailyCheckIn.read(preferences, now);
        if (day.claimedToday) return false;
        final stage = TPHomeStage.current(_local);
        final prize = day.day == 7 ? TPHomeProgress.offer(game, stage) : null;
        if (prize != null) {
          final settlement = await TPHomeProgress.settleReward(
            stage,
            prize,
            daySevenCheckIn: now,
          );
          if (settlement == null) return false;
          reward = (stage: stage, amount: settlement.displayAmount);
        } else if (!await TPDailyCheckIn.claim(preferences, now)) {
          return false;
        }
        if (mounted) {
          setState(() {
            _checkIn = TPDailyCheckIn.read(preferences, now);
            if (reward != null) _offerState = null;
          });
        }
        return true;
      } catch (error) {
        ASLogger.instance.warning('Unable to claim the home check-in: $error');
        return false;
      }
    }

    _rewardInProgress = true;
    try {
      await TPDialogs.showDailyCheckIn(
        context,
        day: checkIn.day,
        completedDays: checkIn.completedDays,
        onClaim: () =>
            pendingClaim ??= claim().whenComplete(() => pendingClaim = null),
      );
      await pendingClaim;
      final earned = reward;
      if (mounted && earned != null) {
        await _showEarnings(earned.stage, earned.amount);
      }
    } finally {
      _rewardInProgress = false;
    }
  }

  void _updateRankOffers(TPRankStealSchedule steals) {
    final game = _game;
    final balance = _local.tp_dolas_number;
    if (game == null || balance == _rankOfferBalance) return;
    _rankOfferBalance = balance;
    _rankDollarOffers.clear();
    for (final player in steals.players) {
      final amount = game.rankMoneyPrize(balance, random: _random);
      if (amount != null && amount > 0) _rankDollarOffers[player] = amount;
    }
  }

  Future<void> _showRankDetails(TPUserData player, double prize) async {
    final steals = _rankSteals;
    if (widget.isOnboarding ||
        _rewardInProgress ||
        steals == null ||
        !steals.canSteal(player) ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    const withdrawals = TPPaymentConfig.withdrawalAmounts;
    final bulletinAmounts = List.generate(
      3,
      (_) => withdrawals[_random.nextInt(withdrawals.length)],
    );
    _rewardInProgress = true;
    try {
      final approved = await TPDialogs.showRankDetails(
        context,
        player: player,
        bulletinAmounts: bulletinAmounts,
        rewardDollars: prize,
        onAdLimit: widget.onDice,
      );
      if (approved != true) return;
      final credited = await TPHomeProgress.grantRankDollars(prize);
      if (credited <= 0) return;
      if (identical(_rankSteals, steals)) steals.use(player);
      if (mounted) {
        setState(() => _offerState = null);
        await _showEarnings(
          TPHomeStage.cash,
          credited,
          treeStage: TPHomeStage.current(_local),
        );
      }
    } catch (error) {
      ASLogger.instance.warning(
        'Unable to claim the ranked cash reward: $error',
      );
    } finally {
      _rewardInProgress = false;
    }
  }

  Future<void> _loadRank() async {
    final players = await TPUserDataManager.getPSUserData();
    final steals = await TPRankStealSchedule.load(players);
    if (!mounted) return;
    setState(() {
      _rankSteals = steals;
      _rankOfferBalance = null;
      _rankDollarOffers.clear();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isVisible = TickerMode.valuesOf(context).enabled;
    _visible = isVisible;
    _ensureBubbleDeadline();
    _maybeShowDailyCheckIn();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
      _breathing.stop();
      if (_birdPhase == _TPBirdPhase.arriving) _birdFlight.value = 1;
    } else if (!isVisible) {
      _intro.stop();
      _breathing.stop();
    } else {
      if (!_intro.isCompleted && !_intro.isAnimating) _intro.forward();
      if (!_breathing.isAnimating) _breathing.repeat();
    }
    _syncBird();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _birdTimer?.cancel();
    _rankSteals?.checkpoint();
    _rankSchedule.dispose();
    _intro.dispose();
    _breathing.dispose();
    _birdFlight.dispose();
    _birdCollection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _local,
    builder: (context, child) => _buildHome(),
  );

  Widget _buildHome() {
    final stage = TPHomeStage.current(_local);
    final steals = _rankSteals;
    _updateOffers(stage);
    if (steals != null) _updateRankOffers(steals);
    return ColoredBox(
      color: TPHomePage.backgroundColor,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final contentWidth = math.min(constraints.maxWidth, 450.0);
          Widget fitWidth(Widget child) => Center(
            child: SizedBox(
              width: contentWidth,
              child: FittedBox(
                fit: BoxFit.fitWidth,
                alignment: Alignment.topCenter,
                child: SizedBox(width: 375, child: child),
              ),
            ),
          );

          return CustomScrollView(
            key: const PageStorageKey('tp-home-scroll'),
            slivers: [
              SliverToBoxAdapter(
                child: fitWidth(
                  _buildOverview(stage, contentWidth / 375, steals),
                ),
              ),
              if (steals != null)
                SliverList.builder(
                  itemCount: steals.players.length - 3,
                  itemBuilder: (context, index) {
                    final player = steals.players[index + 3];
                    final reward = steals.canSteal(player)
                        ? _rankDollarOffers[player]
                        : null;
                    return fitWidth(
                      Padding(
                        padding: EdgeInsets.only(
                          top: 5,
                          bottom: index == steals.players.length - 4 ? 10 : 0,
                        ),
                        child: Center(
                          child: _TPHomeRankRow(
                            rank: index + 4,
                            player: player,
                            rewardDollars: reward,
                            handMotion: _breathing,
                            onTap: reward == null
                                ? null
                                : () => unawaited(
                                    _showRankDetails(player, reward),
                                  ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildOverview(
    TPHomeStage stage,
    double scale,
    TPRankStealSchedule? steals,
  ) {
    final birdLanded = _birdPhase == _TPBirdPhase.landed;
    final collecting = _birdPhase == _TPBirdPhase.collecting;
    final birdVisible =
        birdLanded || collecting || _birdPhase == _TPBirdPhase.arriving;
    final firstBird =
        _preferences?.containsKey(TPHomeProgress.birdsCollectedKey) == false;
    final chestReady = _birdChestReady && !widget.isOnboarding;
    return Column(
      children: [
        Stack(
          children: [
            Column(
              children: [
                TPHomeHeader(
                  balanceKey: _balanceCardKey,
                  onCash: widget.onCash,
                  progress: _balanceProgress,
                  showHomeStage: true,
                ),
                const SizedBox(height: 7),
                _TPHomeGarden(
                  onDice: widget.onDice,
                  onQuiz: widget.onQuiz,
                  showTree: widget.showTree,
                  intro: _intro,
                  breathing: _breathing,
                  stage: stage,
                  offers: _offers,
                  cooldown: _bubbleWaiting,
                  checkIn: _checkIn,
                  onCheckIn: _canCheckIn
                      ? () => unawaited(_showDailyCheckIn())
                      : null,
                  onClaim: _claimBubble,
                ),
                _TPHomeReward(
                  progress: _rewardProgress,
                  breathing: _breathing,
                  shakeOrigin: _chestShakeOrigin,
                  collected: _birdsCollected,
                  goal: _birdGoal,
                  showHint: birdLanded || chestReady,
                  onChest: chestReady
                      ? () => unawaited(_claimBirdChest())
                      : null,
                ),
              ],
            ),
            if (birdVisible && !widget.isOnboarding && scale > 0)
              Positioned.fill(
                child: _TPHomeBird(
                  flight: collecting ? _birdCollection : _birdFlight,
                  scale: scale,
                  progressFraction: collecting
                      ? _birdsCollected / _birdGoal
                      : null,
                  guide: birdLanded && firstBird ? _breathing : null,
                  onTap: birdLanded ? () => unawaited(_collectBird()) : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        if (steals != null)
          _TPHomePodium(
            players: steals.players,
            handMotion: _breathing,
            rewardFor: (player) =>
                steals.canSteal(player) ? _rankDollarOffers[player] : null,
            onTap: (player, amount) =>
                unawaited(_showRankDetails(player, amount)),
          ),
      ],
    );
  }
}

String _tpHomeAsset(String name) => 'assets/image/home/tp_home_$name.png';

class TPHomeHeader extends StatelessWidget {
  const TPHomeHeader({
    super.key,
    this.balanceKey,
    this.onCash,
    this.progress = const AlwaysStoppedAnimation<double>(1),
    this.showHomeStage = false,
  });

  final VoidCallback? onCash;
  final Key? balanceKey;
  final Animation<double> progress;
  final bool showHomeStage;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(15, 3, 15, 5),
          child: Align(
            alignment: Alignment.centerRight,
            child: TPHomeSettings(),
          ),
        ),
        TPHomeBalance(
          key: balanceKey,
          onCash: onCash,
          progress: progress,
          showHomeStage: showHomeStage,
        ),
      ],
    );
  }
}

class TPHomeSettings extends StatelessWidget {
  const TPHomeSettings({super.key});

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF818DA3);
    const radius = BorderRadius.all(Radius.circular(47));
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        width: 84,
        height: 25,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFE7E9EF)),
          borderRadius: radius,
        ),
        child: Semantics(
          button: true,
          child: InkWell(
            borderRadius: radius,
            onTap: () =>
                TPDialogs.showAccount(context, TPAccountDialogKind.settings),
            child: Row(
              children: [
                const SizedBox(width: 5),
                TPImg(name: _tpHomeAsset('setting'), size: 14),
                const SizedBox(width: 10),
                const Expanded(
                  child: TPText(
                    text: 'Setting',
                    size: 12,
                    color: color,
                    weight: FontWeight.w500,
                    align: TextAlign.start,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TPHomeBalance extends StatelessWidget {
  const TPHomeBalance({
    super.key,
    required this.onCash,
    required this.progress,
    this.showHomeStage = false,
    this.rewardStage,
    this.startingBalance,
    this.rollMilliseconds = 1000,
  });

  final VoidCallback? onCash;
  final Animation<double> progress;
  final bool showHomeStage;
  final TPHomeStage? rewardStage;
  final double? startingBalance;
  final int rollMilliseconds;

  @override
  Widget build(BuildContext context) {
    return TPDollarBalance.builder(
      startingBalance: startingBalance,
      rollMilliseconds: rollMilliseconds,
      builder: (context, amount) =>
          _buildCard(TPLocalProvider.instance, amount),
    );
  }

  Widget _buildCard(TPLocalProvider local, double amount) {
    const radius = BorderRadius.all(Radius.circular(12));
    final stage =
        rewardStage ??
        (showHomeStage ? TPHomeStage.current(local) : TPHomeStage.cash);
    final gold = stage == TPHomeStage.goldApple;
    final isApple = stage == TPHomeStage.redApple || gold;
    final goal = gold
        ? TPHomeProgress.goldAppleGoal
        : TPHomeProgress.redAppleGoal;
    final apples = local.tp_pig_level_index.clamp(0.0, goal.toDouble());
    String count(double value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 2);
    final cashGoal = TPPaymentConfig.money(
      TPPaymentConfig.firstWithdrawalAmount,
      decimals: 0,
    );
    final balance = TPPaymentConfig.money(amount);
    final cashApp =
        TPPaymentConfig.paymentIndex(local.tp_account_seled_index) == 1;
    final logo = switch (stage) {
      TPHomeStage.cash =>
        cashApp
            ? 'assets/image/cash/tp_cash_cashapp_idle.png'
            : _tpHomeAsset('paypal'),
      TPHomeStage.withdrawal => _tpHomeAsset('rank_avatar'),
      TPHomeStage.redApple => 'assets/image/dialog/event/red_apple.png',
      TPHomeStage.goldApple => 'assets/image/dialog/event/gold_apple.png',
    };
    final remaining = count(goal - apples);
    final footer = switch (stage) {
      TPHomeStage.cash => 'Current earnings $balance / $cashGoal',
      TPHomeStage.redApple =>
        'Only $remaining apples left —Cashout is almost ready!',
      TPHomeStage.withdrawal => 'Complete your withdrawal task to continue.',
      TPHomeStage.goldApple =>
        '$remaining golden apples left — Can’t wait to withdraw!',
    };
    final fraction = switch (stage) {
      TPHomeStage.cash =>
        (amount / TPPaymentConfig.firstWithdrawalAmount).clamp(0.0, 1.0),
      TPHomeStage.withdrawal => 0.0,
      _ => apples / goal,
    };
    final colors = switch (stage) {
      TPHomeStage.redApple => const [Color(0xFFEB785D), Color(0xFFBA392E)],
      TPHomeStage.goldApple => const [Color(0xFFEAA433), Color(0xFF96621F)],
      TPHomeStage.cash when cashApp => const [
        Color(0xFF219B56),
        Color(0xFF10643A),
      ],
      _ => const [Color(0xFF286DF9), Color(0xFF0A48B2)],
    };
    const balanceStyle = TextStyle(
      color: Colors.white,
      height: 1,
      fontSize: 28,
      fontWeight: FontWeight.bold,
    );

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: const ValueKey('tp-home-earnings'),
        onTap: onCash,
        child: SizedBox(
          width: 375,
          height: 101,
          child: Stack(
            children: [
              Positioned(
                left: 15,
                right: 15,
                top: 0,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(colors: colors),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x26000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: radius,
                    child: TPImg(name: _tpHomeAsset('card_pattern')),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                top: 10,
                width: 56,
                height: 42,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: radius,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: TPImg(name: logo, fit: BoxFit.contain),
                  ),
                ),
              ),
              Positioned(
                left: 76,
                top: 15,
                width: 140,
                height: 37,
                child: isApple
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TPText(
                            text: gold ? 'Golden Apple Tree' : 'Red Apple Tree',
                            size: 10,
                            color: Colors.white,
                            weight: FontWeight.w600,
                          ),
                          TPText(
                            text: '${count(apples)} / $goal',
                            size: 18,
                            color: Colors.white,
                            weight: FontWeight.bold,
                          ),
                        ],
                      )
                    : stage == TPHomeStage.withdrawal
                    ? TPText(
                        text: TPPaymentConfig.money(
                          TPPaymentConfig.withdrawalAmounts[local
                              .tp_tx_ing_number
                              .clamp(
                                0,
                                TPPaymentConfig.withdrawalAmounts.length - 1,
                              )],
                          decimals: 0,
                        ),
                        size: 24,
                        color: Colors.white,
                        weight: FontWeight.bold,
                      )
                    : TPDollarBalance.label(
                        amount,
                        style: balanceStyle,
                        dollarStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
              ),
              Positioned(
                left: 227,
                top: 16,
                width: 113,
                height: 30,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(35),
                  ),
                  child: TPText(
                    text: stage == TPHomeStage.withdrawal
                        ? 'In Progress'
                        : 'Withdraw',
                    size: 14,
                    color: Color(0xFF1361F7),
                    weight: FontWeight.w500,
                  ),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                top: 60,
                height: 16,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0x55000000),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: AnimatedBuilder(
                    animation: progress,
                    builder: (context, child) {
                      final value = progress.value * fraction;
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned(
                            key: const ValueKey('tp-home-balance-fill'),
                            left: 2,
                            width: 323 * value,
                            top: 2,
                            bottom: 2,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color(0xFF28BEF9),
                                borderRadius: BorderRadius.all(
                                  Radius.circular(37),
                                ),
                              ),
                            ),
                          ),
                          TPStrokeText(
                            text: stage == TPHomeStage.withdrawal
                                ? 'Pending'
                                : '${(100 * value).round()}%',
                            size: 14,
                            color: Colors.white,
                            skColor: colors.last,
                            skWidth: 1,
                            weight: FontWeight.w500,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                top: 81,
                height: 17,
                child: TPFitText(
                  span: TextSpan(
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFF9F9F9),
                    ),
                    text: footer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TPHomeGarden extends StatelessWidget {
  const _TPHomeGarden({
    required this.onDice,
    required this.onQuiz,
    required this.showTree,
    required this.intro,
    required this.breathing,
    required this.stage,
    required this.offers,
    required this.cooldown,
    required this.checkIn,
    required this.onCheckIn,
    required this.onClaim,
  });

  final VoidCallback? onDice;
  final VoidCallback? onQuiz;
  final bool showTree;
  final Animation<double> intro;
  final Animation<double> breathing;
  final TPHomeStage stage;
  final List<double?> offers;
  final Duration cooldown;
  final TPDailyCheckIn? checkIn;
  final VoidCallback? onCheckIn;
  final Future<void> Function(TPHomeStage, double, {required bool timed})
  onClaim;

  static const _moneyColor = Color(0xFF0FA669);
  static const _firstBubbleDelay = 180;
  static const _bubbleStagger = 360;
  static const _bubbleEntranceDuration = 320;
  static const height = 238.0;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final motion = Listenable.merge([intro, breathing]);

    final appleAsset = TPHomeProgress.appleAsset(stage);
    _TPHomeShortcut rewardBubble(int index, {bool timed = false}) {
      final amount = offers[index];
      final locked = timed && cooldown > Duration.zero;
      final seconds = (cooldown.inMilliseconds + 999) ~/ 1000;
      final time = [
        seconds ~/ 3600,
        seconds ~/ 60 % 60,
        seconds % 60,
      ].map((part) => part.toString().padLeft(2, '0')).join(':');
      return _TPHomeShortcut(
        icon: 'cash',
        image: appleAsset,
        iconSize: appleAsset == null ? const Size(35, 34) : const Size(29, 29),
        dimmed: locked,
        label: amount == null
            ? null
            : TPHomeProgress.rewardLabel(stage, amount),
        labelTop: 56,
        labelColor: switch (stage) {
          TPHomeStage.redApple => const Color(0xFFB5322B),
          TPHomeStage.goldApple => const Color(0xFF996718),
          _ => _moneyColor,
        },
        decoration: locked
            ? Positioned(
                top: 24,
                left: 7,
                width: 59,
                child: TPText(
                  text: time,
                  size: 10,
                  color: const Color(0xFF1D1A32),
                  weight: FontWeight.w500,
                ),
              )
            : timed
            ? null
            : const Positioned(left: 44, top: -1, child: TPAdBadge()),
        onTap: locked || amount == null
            ? null
            : () => unawaited(onClaim(stage, amount, timed: timed)),
      );
    }

    Widget bubble({
      required int order,
      required double left,
      required double top,
      required _TPHomeShortcut child,
    }) {
      final delay = _firstBubbleDelay + order * _bubbleStagger;
      return Positioned(
        key: ValueKey('tp-home-bubble-$order'),
        left: left,
        top: top,
        child: reduceMotion
            ? child
            : AnimatedBuilder(
                animation: motion,
                child: child,
                builder: (context, child) {
                  final reveal =
                      ((intro.value * _tpHomeIntroMilliseconds - delay) /
                              _bubbleEntranceDuration)
                          .clamp(0.0, 1.0);
                  final rise = Curves.easeOutBack.transform(reveal);
                  final phase =
                      breathing.value -
                      (delay + _bubbleEntranceDuration) /
                          _tpHomeBreathingMilliseconds;
                  final breath = reveal == 1
                      ? (1 - math.cos(phase * 2 * math.pi)) / 2
                      : 0.0;

                  return IgnorePointer(
                    ignoring: reveal == 0,
                    child: Opacity(
                      opacity: Curves.easeOutCubic.transform(reveal),
                      child: Transform.translate(
                        offset: Offset(0, 14 * (1 - rise) - 1.8 * breath),
                        child: Transform.scale(
                          scale: 0.74 + 0.26 * rise + 0.075 * breath,
                          child: child,
                        ),
                      ),
                    ),
                  );
                },
              ),
      );
    }

    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (showTree) ...const [
            Positioned(
              left: 139,
              top: 211,
              width: 108,
              height: 15,
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox.square(
                  dimension: 30,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [Color(0x33000000), Color(0x00000000)],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 91,
              top: 30,
              width: 194,
              height: 194,
              child: TPHomeTree(),
            ),
          ],
          bubble(
            order: 0,
            left: 31,
            top: 0,
            child: _TPHomeShortcut(
              icon: 'dice',
              iconSize: Size(30, 32),
              label: 'Lucky Dice',
              labelTop: 41,
              onTap: onDice,
            ),
          ),
          bubble(
            order: 1,
            left: 270,
            top: 0,
            child: _TPHomeShortcut(
              icon: 'quiz',
              iconSize: Size(29, 31),
              label: 'Quiz',
              labelTop: 44,
              onTap: onQuiz,
            ),
          ),
          bubble(order: 2, left: 6, top: 88, child: rewardBubble(0)),
          bubble(
            order: 3,
            left: 294,
            top: 79,
            child: _TPHomeShortcut(
              icon: 'calendar',
              iconSize: const Size(29, 30),
              decoration: _TPHomeCalendarDecoration(
                day: checkIn?.day ?? 1,
                showBadge: onCheckIn != null && checkIn?.claimedToday == false,
              ),
              onTap: onCheckIn,
            ),
          ),
          bubble(
            order: 4,
            left: 35.5,
            top: 158,
            child: rewardBubble(2, timed: true),
          ),
          bubble(order: 5, left: 269, top: 158, child: rewardBubble(1)),
        ],
      ),
    );
  }
}

class _TPHomeBird extends StatelessWidget {
  const _TPHomeBird({
    required this.flight,
    required this.scale,
    this.progressFraction,
    this.guide,
    this.onTap,
  });

  final Animation<double> flight;
  final double scale;
  final double? progressFraction;
  final Animation<double>? guide;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final rewardTop = constraints.maxHeight - _TPHomeReward.height;
      final gardenLanding = Offset(114, rewardTop - _TPHomeGarden.height + 162);
      final fraction = progressFraction;
      final collecting = fraction != null;
      final start = collecting ? gardenLanding : Offset(8 / scale, 50 / scale);
      final landing = collecting
          ? Offset(0, rewardTop) +
                _TPHomeReward.markerCenter(fraction) -
                const Offset(28, 29)
          : gardenLanding;
      final departure =
          start +
          (collecting
              ? Offset((landing.dx - start.dx) * .28, -18)
              : const Offset(82, -12));
      final approach =
          landing +
          (collecting ? const Offset(0, -38) : const Offset(-26, -72));

      return AnimatedBuilder(
        animation: flight,
        builder: (context, _) {
          final elapsed = flight.value;
          final progress = Curves.easeOutQuad.transform(elapsed);
          final remaining = 1 - progress;
          final position =
              start * math.pow(remaining, 3).toDouble() +
              departure * (3 * remaining * remaining * progress) +
              approach * (3 * remaining * progress * progress) +
              landing * math.pow(progress, 3).toDouble();
          final wingStrength =
              1 -
              const Interval(
                .75,
                1,
                curve: Curves.easeInOut,
              ).transform(elapsed);
          final flapPhase = elapsed * (collecting ? 3 : 6) * 2 * math.pi;
          final height = position.dy + 2.5 * math.sin(flapPhase) * wingStrength;
          final tilt = (-.10 + .22 * progress) * wingStrength;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: position.dx,
                top: height,
                width: 56,
                height: 58,
                child: Transform.scale(
                  scale: collecting
                      ? 1 - .65 * Curves.easeIn.transform(elapsed)
                      : 1,
                  child: Transform.rotate(
                    angle: tilt,
                    child: IgnorePointer(
                      ignoring: onTap == null,
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          key: const ValueKey('tp-home-collect-bird'),
                          onTap: onTap,
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              if (wingStrength > 0)
                                Positioned(
                                  left: 3,
                                  top: 27,
                                  child: Opacity(
                                    opacity: wingStrength,
                                    child: Transform.rotate(
                                      angle:
                                          (.12 +
                                              .63 * math.cos(flapPhase + .4)) *
                                          wingStrength,
                                      alignment: const Alignment(.9, .05),
                                      child: const CustomPaint(
                                        size: Size(27, 15),
                                        painter: _TPBirdWingPainter(far: true),
                                      ),
                                    ),
                                  ),
                                ),
                              const TPImg(
                                key: ValueKey('tp-home-bird-sprite'),
                                name: 'assets/image/home/tp_home_bird.png',
                                width: 48,
                                height: 57,
                                fit: BoxFit.contain,
                              ),
                              if (wingStrength > 0)
                                Positioned(
                                  left: 1,
                                  top: 28,
                                  child: Opacity(
                                    opacity: wingStrength,
                                    child: Transform.rotate(
                                      key: const ValueKey('tp-home-bird-wing'),
                                      angle:
                                          (.14 + .77 * math.cos(flapPhase)) *
                                          wingStrength,
                                      alignment: const Alignment(.9, .05),
                                      child: const CustomPaint(
                                        size: Size(29, 17),
                                        painter: _TPBirdWingPainter(),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (guide case final animation?)
                Positioned(
                  left: position.dx + 40,
                  top: height + 35,
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: animation,
                      child: const TPImg(
                        key: ValueKey('tp-home-bird-tap-guide'),
                        name:
                            'assets/image/onboarding/06_10/tp_onboarding_06_tap_hand.png',
                        width: 38,
                        height: 34,
                        fit: BoxFit.contain,
                      ),
                      builder: (context, child) {
                        final tap =
                            (1 - math.cos(2 * math.pi * animation.value)) / 2;
                        return Transform.translate(
                          offset: Offset(-6 * tap, -7 * tap),
                          child: child,
                        );
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      );
    },
  );
}

class _TPBirdWingPainter extends CustomPainter {
  const _TPBirdWingPainter({this.far = false});

  final bool far;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 29, size.height / 17);
    final wing = Path()
      ..moveTo(27, 5)
      ..cubicTo(22, 1, 14, 0, 4, 1)
      ..quadraticBezierTo(-1, 1, 2, 5)
      ..quadraticBezierTo(4, 8, 9, 9)
      ..quadraticBezierTo(5, 9, 6, 11)
      ..quadraticBezierTo(8, 14, 15, 14)
      ..quadraticBezierTo(12, 15, 14, 16)
      ..cubicTo(20, 18, 28, 13, 28, 9)
      ..quadraticBezierTo(29, 7, 27, 5)
      ..close();
    canvas.drawPath(
      wing,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: far
              ? const [Color(0xFFFFD953), Color(0xFFE79514)]
              : const [Color(0xFFFFE374), Color(0xFFF7A616)],
        ).createShader(const Rect.fromLTWH(0, 0, 29, 17)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TPBirdWingPainter oldDelegate) =>
      far != oldDelegate.far;
}

class _TPHomeShortcut extends StatelessWidget {
  const _TPHomeShortcut({
    required this.icon,
    required this.iconSize,
    this.image,
    this.label,
    this.labelColor = const Color(0xFF383F38),
    this.labelTop = 42,
    this.dimmed = false,
    this.decoration,
    this.onTap,
  });

  final String icon;
  final Size iconSize;
  final String? image;
  final String? label;
  final Color labelColor;
  final double labelTop;
  final bool dimmed;
  final Widget? decoration;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final artwork = Stack(
      children: [
        Positioned(
          left: 7,
          top: 0,
          width: 58.33,
          height: 58.33,
          child: TPImg(name: _tpHomeAsset('button_back')),
        ),
        Positioned(
          left: (72 - iconSize.width) / 2,
          top: 30 - iconSize.height / 2,
          child: TPImg(
            name: image ?? _tpHomeAsset(icon),
            width: iconSize.width,
            height: iconSize.height,
          ),
        ),
      ],
    );
    final art = SizedBox(
      width: 72,
      height: label == null ? 68 : math.max(68, labelTop + 17),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: dimmed
                ? ColorFiltered(
                    colorFilter: const ColorFilter.matrix([
                      .21,
                      .72,
                      .07,
                      0,
                      0,
                      .21,
                      .72,
                      .07,
                      0,
                      0,
                      .21,
                      .72,
                      .07,
                      0,
                      0,
                      0,
                      0,
                      0,
                      .65,
                      0,
                    ]),
                    child: artwork,
                  )
                : artwork,
          ),
          if (label case final label?)
            Positioned(
              left: 0,
              right: 0,
              top: labelTop,
              child: TPText(
                text: label,
                size: 14,
                color: labelColor,
                weight: FontWeight.w500,
              ),
            ),
          ?decoration,
        ],
      ),
    );
    if (onTap == null) return art;

    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: onTap,
          child: art,
        ),
      ),
    );
  }
}

class _TPHomeCalendarDecoration extends StatelessWidget {
  const _TPHomeCalendarDecoration({required this.day, required this.showBadge});

  final int day;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        children: [
          if (showBadge)
            Positioned(
              left: 49,
              top: 4,
              child: TPImg(name: _tpHomeAsset('calendar_badge'), size: 20),
            ),
          Positioned(
            left: 7,
            top: 48,
            width: 58,
            height: 18,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFF1F1F1)),
                borderRadius: BorderRadius.circular(18),
              ),
              child: TPFitText(
                align: TextAlign.center,
                span: TextSpan(
                  style: const TextStyle(
                    color: Color(0xFF383F38),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                  children: [
                    const TextSpan(text: 'Day '),
                    TextSpan(
                      text: day.toString().padLeft(2, '0'),
                      style: const TextStyle(color: Color(0xFFFD6D28)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TPHomeReward extends StatelessWidget {
  const _TPHomeReward({
    required this.progress,
    required this.breathing,
    required this.shakeOrigin,
    required this.collected,
    required this.goal,
    required this.showHint,
    required this.onChest,
  });

  static const height = 59.0;
  static Offset markerCenter(double fraction) =>
      Offset(32.5 + 205 * fraction, 25.5);

  final Animation<double> progress;
  final Animation<double> breathing;
  final double shakeOrigin;
  final int collected;
  final int goal;
  final bool showHint;
  final VoidCallback? onChest;

  @override
  Widget build(BuildContext context) {
    final fraction = (collected / goal).clamp(0.0, 1.0);
    final animate = !MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned(
            left: 22,
            right: 22,
            top: 11,
            height: 47,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFF9F9F9),
                border: Border.all(color: const Color(0xFFF5F6FB)),
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x26000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 32,
            top: 24,
            width: 209,
            height: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFE3E7EF),
                borderRadius: BorderRadius.circular(39),
              ),
            ),
          ),
          Positioned(
            left: 24,
            top: 15,
            width: 226,
            height: 21,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraction),
              duration: animate
                  ? const Duration(milliseconds: 440)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              child: TPImg(name: _tpHomeAsset('bird'), width: 17, height: 21),
              builder: (context, target, bird) => AnimatedBuilder(
                animation: progress,
                child: bird,
                builder: (context, bird) {
                  final value = progress.value * target;
                  return Stack(
                    children: [
                      Positioned(
                        key: const ValueKey('tp-home-reward-fill'),
                        left: 9,
                        top: 10,
                        width: 209 * value,
                        height: 5,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0xFF10CF82),
                            borderRadius: BorderRadius.all(Radius.circular(41)),
                          ),
                        ),
                      ),
                      Positioned(
                        key: const ValueKey('tp-home-reward-bird'),
                        left: markerCenter(value).dx - 32.5,
                        top: 0,
                        child: bird!,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          Positioned(
            left: 250,
            top: 19,
            width: 26,
            height: 16,
            child: TPText(
              text: '$collected/$goal',
              size: 9,
              color: const Color(0xFF574762),
              weight: FontWeight.w500,
            ),
          ),
          Positioned(
            left: 32,
            top: 37,
            width: 212,
            height: 17,
            child: TPFitText(
              span: TextSpan(
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 10,
                  fontStyle: FontStyle.italic,
                ),
                children: [
                  const TextSpan(text: 'Collect '),
                  TextSpan(
                    text: '${(fraction * 100).round()}%',
                    style: const TextStyle(
                      color: Color(0xFF129272),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const TextSpan(text: ' Golden Bird to claim your reward'),
                ],
              ),
            ),
          ),
          Positioned(
            left: 276,
            top: 0,
            child: IgnorePointer(
              ignoring: onChest == null,
              child: AnimatedBuilder(
                animation: breathing,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    key: const ValueKey('tp-home-bird-chest'),
                    onTap: onChest,
                    child: TPImg(
                      name: _tpHomeAsset('chest'),
                      width: 56,
                      height: 48,
                    ),
                  ),
                ),
                builder: (context, chest) {
                  final phase = const Interval(
                    0,
                    .28,
                  ).transform((breathing.value - shakeOrigin) % 1);
                  final angle = animate && onChest != null
                      ? .15 *
                            math.sin(math.pi * phase) *
                            math.sin(6 * math.pi * phase)
                      : 0.0;
                  return Transform.rotate(
                    key: const ValueKey('tp-home-bird-chest-shake'),
                    angle: angle,
                    alignment: Alignment.bottomCenter,
                    child: chest,
                  );
                },
              ),
            ),
          ),
          if (showHint)
            const Positioned(
              left: 245,
              bottom: 7,
              width: 100,
              height: 12,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFFEED6FF),
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                  ),
                  child: TPText(
                    text: 'Reward ready to claim',
                    size: 8,
                    color: Color(0xFF574762),
                    weight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TPHomePodium extends StatelessWidget {
  const _TPHomePodium({
    required this.players,
    required this.handMotion,
    required this.rewardFor,
    required this.onTap,
  });

  final List<TPUserData> players;
  final Animation<double> handMotion;
  final double? Function(TPUserData) rewardFor;
  final void Function(TPUserData, double) onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 142,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 20,
            top: -3,
            child: TPImg(name: _tpHomeAsset('podium'), width: 337, height: 150),
          ),
          Positioned(
            left: 24,
            top: 10,
            child: _TPHomePodiumPlayer(
              medal: 'silver',
              avatarOffset: 29,
              player: players[1],
              rewardDollars: rewardFor(players[1]),
              handMotion: handMotion,
              onTap: onTap,
              color: const Color(0xFF1D5BBA),
              detailColor: const Color(0xFF63626D),
            ),
          ),
          Positioned(
            left: 136,
            top: 0,
            child: _TPHomePodiumPlayer(
              medal: 'gold',
              avatarOffset: 26,
              player: players[0],
              rewardDollars: rewardFor(players[0]),
              handMotion: handMotion,
              onTap: onTap,
              color: const Color(0xFFCF6001),
              detailColor: const Color(0xFF8E4D1D),
            ),
          ),
          Positioned(
            left: 248,
            top: 10,
            child: _TPHomePodiumPlayer(
              medal: 'bronze',
              avatarOffset: 29,
              player: players[2],
              rewardDollars: rewardFor(players[2]),
              handMotion: handMotion,
              onTap: onTap,
              color: const Color(0xFFE94818),
              detailColor: const Color(0xFF685349),
            ),
          ),
        ],
      ),
    );
  }
}

class _TPHomePodiumPlayer extends StatelessWidget {
  const _TPHomePodiumPlayer({
    required this.medal,
    required this.avatarOffset,
    required this.player,
    required this.rewardDollars,
    required this.handMotion,
    required this.onTap,
    required this.color,
    required this.detailColor,
  });

  final String medal;
  final double avatarOffset;
  final TPUserData player;
  final double? rewardDollars;
  final Animation<double> handMotion;
  final void Function(TPUserData, double) onTap;
  final Color color;
  final Color detailColor;

  @override
  Widget build(BuildContext context) {
    final earnings = TPPaymentConfig.money(player.totalEarning);
    final reward = rewardDollars;
    final ringColor = switch (medal) {
      'silver' => const Color(0xFF8EBBE4),
      'gold' => const Color(0xFFF9BB30),
      _ => const Color(0xFFED9A72),
    };
    final tile = SizedBox(
      width: 105,
      height: 132,
      child: Stack(
        children: [
          Positioned(
            left: switch (medal) {
              'silver' => 8,
              'gold' => 7,
              _ => 5,
            },
            top: 5,
            child: TPImg(
              name: _tpHomeAsset('${medal}_medal'),
              width: 18,
              height: 25,
            ),
          ),
          Positioned(
            left: avatarOffset - 2,
            top: 14,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: ringColor,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: ClipOval(
                child: TPImg(
                  name: player.avatarAsset,
                  size: 48,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          if (reward != null)
            Positioned(
              top: 62,
              left: 28,
              width: 49,
              height: 13,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0xFFEBF6EE),
                  borderRadius: BorderRadius.all(Radius.circular(7)),
                ),
                child: TPText(
                  key: ValueKey('tp-rank-reward-${player.username}'),
                  text: TPPaymentConfig.money(reward),
                  size: 8,
                  color: const Color(0xFF16B02E),
                  weight: FontWeight.bold,
                ),
              ),
            ),
          if (reward != null)
            Positioned(
              right: 6,
              top: 55,
              child: _TPRankStealHand(
                key: ValueKey('tp-rank-steal-${player.username}'),
                animation: handMotion,
                rankIndex: player.id,
                size: 23,
              ),
            ),
          Positioned(
            left: 3,
            right: 3,
            top: 76,
            height: 16,
            child: TPText(
              text: player.username,
              size: 12,
              color: color,
              weight: FontWeight.w500,
            ),
          ),
          Positioned(
            left: 3,
            right: 3,
            top: 98,
            height: 12,
            child: _TPHomeRankDetail(
              title: 'Total earning: ',
              value: earnings,
              color: detailColor,
              valueColor: color,
              size: 9,
              align: TextAlign.center,
            ),
          ),
          Positioned(
            left: 3,
            right: 3,
            top: 111,
            height: 12,
            child: _TPHomeRankDetail(
              title: 'Ads watched: ',
              value: '${player.adsWatched}',
              color: detailColor,
              valueColor: color,
              size: 9,
              align: TextAlign.center,
            ),
          ),
        ],
      ),
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: reward == null ? null : () => onTap(player, reward),
        child: tile,
      ),
    );
  }
}

class _TPHomeRankRow extends StatelessWidget {
  const _TPHomeRankRow({
    required this.rank,
    required this.player,
    required this.rewardDollars,
    required this.handMotion,
    required this.onTap,
  });

  final int rank;
  final TPUserData player;
  final double? rewardDollars;
  final Animation<double> handMotion;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final earnings = TPPaymentConfig.money(player.totalEarning);
    final reward = rewardDollars;
    final row = Container(
      width: 331,
      height: 49,
      decoration: BoxDecoration(
        color: const Color(0xFFFCFDFE),
        border: Border.all(color: const Color(0xFFF5F6FB)),
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 5,
            width: 26,
            top: 0,
            bottom: 0,
            child: TPFitText(
              align: TextAlign.center,
              span: TextSpan(
                text: '$rank',
                style: const TextStyle(
                  fontSize: 20,
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF52505C),
                ),
              ),
            ),
          ),
          Positioned(
            left: 38,
            top: 4,
            child: ClipOval(
              child: TPImg(
                name: player.avatarAsset,
                size: 40,
                fit: BoxFit.cover,
              ),
            ),
          ),
          Positioned(
            left: 88,
            right: 119,
            top: 4,
            height: 15,
            child: TPText(
              text: player.username,
              size: 12,
              color: Color(0xFF353441),
              weight: FontWeight.w500,
              align: TextAlign.start,
            ),
          ),
          Positioned(
            left: 88,
            right: 119,
            top: 19,
            height: 11,
            child: _TPHomeRankDetail(title: 'Total earning: ', value: earnings),
          ),
          Positioned(
            left: 88,
            right: 119,
            top: 30,
            height: 11,
            child: _TPHomeRankDetail(
              title: 'Ads watched: ',
              value: '${player.adsWatched}',
            ),
          ),
          if (reward != null)
            Positioned(
              right: 12,
              top: 12,
              width: 99,
              height: 24,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFEBF6EE),
                  borderRadius: BorderRadius.circular(45),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TPImg(name: _tpHomeAsset('cash'), size: 16),
                    const SizedBox(width: 7),
                    SizedBox(
                      width: 51,
                      child: TPText(
                        key: ValueKey('tp-rank-reward-${player.username}'),
                        text: TPPaymentConfig.money(reward),
                        size: 10,
                        color: const Color(0xFF16B02E),
                        weight: FontWeight.bold,
                        align: TextAlign.start,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (reward != null)
            Positioned(
              right: 7,
              top: 19,
              child: _TPRankStealHand(
                key: ValueKey('tp-rank-steal-${player.username}'),
                animation: handMotion,
                rankIndex: player.id,
                size: 33,
              ),
            ),
        ],
      ),
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

class _TPRankStealHand extends StatelessWidget {
  const _TPRankStealHand({
    super.key,
    required this.animation,
    required this.rankIndex,
    required this.size,
  });

  final Animation<double> animation;
  final int rankIndex;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        child: TPImg(
          name: _tpHomeAsset('rank_hand'),
          width: size,
          height: size * 30 / 33,
        ),
        builder: (context, child) {
          final phase = (animation.value + rankIndex * .19) % 1;
          final reach = const Interval(
            .04,
            .36,
            curve: Curves.easeInOutCubic,
          ).transform(phase);
          final retract = const Interval(
            .42,
            .71,
            curve: Curves.easeInOutCubic,
          ).transform(phase);
          final opacity =
              const Interval(0, .13).transform(phase) *
              (1 - const Interval(.5, .71).transform(phase));
          final offset =
              Offset(
                8 - 23 * reach + 26 * retract,
                6 - 13 * reach + 6 * retract,
              ) *
              (size / 33);
          return Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: offset,
              child: Transform.rotate(
                angle: -.13 * reach + .15 * retract,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TPHomeRankDetail extends StatelessWidget {
  const _TPHomeRankDetail({
    required this.title,
    required this.value,
    this.color = const Color(0xFF585863),
    this.valueColor = const Color(0xFF54555C),
    this.size = 8,
    this.align = TextAlign.start,
  });

  final String title;
  final String value;
  final Color color;
  final Color valueColor;
  final double size;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return TPFitText(
      align: align,
      span: TextSpan(
        style: TextStyle(color: color, fontSize: size),
        children: [
          TextSpan(text: title),
          TextSpan(
            text: value,
            style: TextStyle(color: valueColor, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
