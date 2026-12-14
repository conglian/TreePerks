import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../TPTool/TPImg.dart';
import '../TPTool/TPStrokeText.dart';
import '../TPTool/TPText.dart';

const _diceArt = 'assets/image/dice/tp_dice_';
const _fortuneArt = 'assets/image/dialog/dice/tp_dialog_dice_wheel_';
const _emptyWheelLabels = <String?>[null, null, null, null, null, null];

/// The twelve dice spaces in clockwise order, starting at the top left.
class TPDiceBoard extends StatelessWidget {
  const TPDiceBoard({
    super.key,
    required this.highlight,
    required this.wheelTiles,
    required this.rewardLabels,
    required this.rewardAsset,
    required this.wheelSymbols,
    required this.wheelThreshold,
    required this.showWheel,
    required this.wheelLink,
    this.wheelRewardLabels = _emptyWheelLabels,
    this.rollingDie,
  }) : assert(wheelThreshold > 0);

  static const _tiles = <(int, int)>[
    (0, 0),
    (0, 1),
    (0, 2),
    (0, 3),
    (1, 3),
    (2, 3),
    (3, 3),
    (3, 2),
    (3, 1),
    (3, 0),
    (2, 0),
    (1, 0),
  ];
  static const _tileTop = [110.0, 178.43, 247.8, 317.18];
  static const tileCount = 12;
  static const wheelBounds = Rect.fromLTWH(116, 171, 141, 143);

  final int? highlight;
  final Set<int> wheelTiles;
  final List<String?> rewardLabels;
  final String rewardAsset;
  final int wheelSymbols;
  final int wheelThreshold;
  final bool showWheel;
  final LayerLink wheelLink;
  final List<String?> wheelRewardLabels;
  final Widget? rollingDie;

  @override
  Widget build(BuildContext context) {
    assert(rewardLabels.length == tileCount);
    final die = rollingDie;
    return Stack(
      children: [
        const Positioned.fill(child: TPImg(name: '${_diceArt}board.png')),
        const Positioned(
          left: 44,
          top: 104,
          width: 287,
          height: 280,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(13)),
              gradient: RadialGradient(
                radius: .76,
                colors: [
                  Color(0xFF700D0D),
                  Color(0xFF700D0D),
                  Color(0xFF983316),
                ],
                stops: [0, .78, 1],
              ),
            ),
          ),
        ),
        for (final (index, (row, column)) in _tiles.indexed)
          Positioned(
            top: _tileTop[row],
            left: 53 + 69.38 * column,
            width: 59.87,
            height: 58.92,
            child: _TPDiceTile(
              key: ValueKey('tp-dice-tile-$index'),
              highlighted: index == highlight,
              isWheel: wheelTiles.contains(index),
              label: rewardLabels[index],
              rewardAsset: rewardAsset,
            ),
          ),
        if (die != null || showWheel)
          Positioned.fromRect(
            rect: wheelBounds,
            child:
                die ??
                CompositedTransformTarget(
                  link: wheelLink,
                  child: TPDiceFortuneFace(
                    key: const ValueKey('tp-dice-board-wheel'),
                    rewardLabels: wheelRewardLabels,
                    rewardAsset: rewardAsset,
                    turns: 0,
                  ),
                ),
          ),
        if (die == null && showWheel)
          Positioned(
            top: 297,
            left: 126,
            width: 123,
            height: 14,
            child: _TPDiceWheelProgress(
              symbols: wheelSymbols,
              threshold: wheelThreshold,
            ),
          ),
      ],
    );
  }
}

class _TPDiceTile extends StatelessWidget {
  const _TPDiceTile({
    super.key,
    required this.highlighted,
    required this.isWheel,
    required this.label,
    required this.rewardAsset,
  });

  final bool highlighted;
  final bool isWheel;
  final String? label;
  final String rewardAsset;

  @override
  Widget build(BuildContext context) {
    final amount = label;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highlighted ? const Color(0xFFFFEEA0) : const Color(0xFFFFF9EB),
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        border: highlighted
            ? Border.all(color: const Color(0xFFFFB23A), width: 2)
            : null,
        boxShadow: const [
          BoxShadow(color: Color(0xFFAE3226), offset: Offset(0, 1)),
          BoxShadow(
            color: Color(0x40000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: isWheel
          ? Center(
              child: Semantics(
                image: true,
                label: 'Wheel symbol',
                child: const SizedBox.square(
                  dimension: 36,
                  child: TPDiceFortuneFace(
                    rewardLabels: _emptyWheelLabels,
                    rewardAsset: '${_diceArt}tile_money.png',
                    turns: 0,
                    showRewards: false,
                  ),
                ),
              ),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(3, 7, 3, 5),
              child: Column(
                children: [
                  TPImg(name: rewardAsset, size: 26, fit: BoxFit.contain),
                  if (amount != null)
                    Expanded(
                      child: TPText(
                        text: amount,
                        size: 16,
                        color: const Color(0xFF119560),
                        weight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _TPDiceWheelProgress extends StatelessWidget {
  const _TPDiceWheelProgress({required this.symbols, required this.threshold});

  final int symbols;
  final int threshold;

  @override
  Widget build(BuildContext context) {
    final progress = (symbols / threshold).clamp(0.0, 1.0);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF270808),
        border: Border.all(color: const Color(0xFFFCAE03)),
        borderRadius: const BorderRadius.all(Radius.circular(84)),
      ),
      child: Stack(
        children: [
          if (progress > 0)
            Positioned.fill(
              left: 2,
              right: 2,
              top: 2,
              bottom: 2,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: progress,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [Color(0xFFFC2955), Color(0xFFF7FB03)],
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(30)),
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(3, 1, 3, 0),
                      child: SizedBox(
                        width: double.infinity,
                        height: 3,
                        child: TPImg(name: '${_diceArt}shine.png'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: TPText(
              key: const ValueKey('tp-dice-wheel-progress'),
              text: '$symbols/$threshold',
              size: 12,
              color: Colors.white,
              weight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Segment zero starts under the stationary pointer. Positive turns are clockwise.
class TPDiceFortuneFace extends StatelessWidget {
  const TPDiceFortuneFace({
    super.key,
    required this.rewardLabels,
    required this.rewardAsset,
    required this.turns,
    this.showRewards = true,
  });

  static const segmentCount = 6;
  static const size = 312.0;

  final List<String?> rewardLabels;
  final String rewardAsset;
  final double turns;
  final bool showRewards;

  @override
  Widget build(BuildContext context) {
    assert(rewardLabels.length == segmentCount);
    return FittedBox(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Transform.rotate(
                angle: turns * 2 * math.pi,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // The center of the ring artwork contains fixed numbers.
                    // The painted segments cover those while retaining the gold rim.
                    const Positioned(
                      left: -10,
                      top: -10,
                      right: -10,
                      bottom: -10,
                      child: TPImg(name: '${_fortuneArt}ring.png'),
                    ),
                    const SizedBox.square(
                      dimension: 280,
                      child: CustomPaint(painter: _TPDiceFortuneSegments()),
                    ),
                    if (showRewards)
                      for (final (index, amount) in rewardLabels.indexed)
                        Positioned.fill(
                          child: Transform.rotate(
                            angle: index * 2 * math.pi / segmentCount,
                            child: Stack(
                              children: [
                                if (amount != null)
                                  Positioned(
                                    left: 116,
                                    top: 29,
                                    width: 80,
                                    height: 26,
                                    child: TPStrokeText(
                                      key: ValueKey(
                                        'tp-dice-wheel-reward-$index',
                                      ),
                                      text: amount,
                                      size: 20,
                                      color: const Color(0xFFDBF71C),
                                      weight: FontWeight.w900,
                                      skWidth: 2.3,
                                      skColor: const Color(0xFF47520C),
                                    ),
                                  ),
                                Positioned(
                                  left: 133,
                                  top: amount == null ? 46 : 57,
                                  width: 46,
                                  height: 46,
                                  child: TPImg(
                                    name: rewardAsset,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
            const Positioned(
              left: 107,
              top: 97,
              width: 98,
              height: 98,
              child: IgnorePointer(
                child: TPImg(name: '${_fortuneArt}center.png'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TPDiceFortuneSegments extends CustomPainter {
  const _TPDiceFortuneSegments();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 1;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final inset = Rect.fromCircle(center: center, radius: radius * .76);
    const colors = [
      Color(0xFFFFD100),
      Color(0xFFFF537C),
      Color(0xFFAADB1C),
      Color(0xFFFF8715),
      Color(0xFF17C0E9),
      Color(0xFFAB53E8),
    ];
    const sweep = 2 * math.pi / TPDiceFortuneFace.segmentCount;
    final fill = Paint();
    final insetFill = Paint()..color = const Color(0x17FFFFFF);
    final divider = Paint()
      ..color = const Color(0xFFAA5705)
      ..strokeWidth = 1.2;
    for (final (index, color) in colors.indexed) {
      final start = -math.pi / 2 - sweep / 2 + sweep * index;
      canvas.drawArc(bounds, start, sweep, true, fill..color = color);
      canvas.drawArc(inset, start, sweep, true, insetFill);
      canvas.drawLine(
        center,
        center + Offset(math.cos(start), math.sin(start)) * radius,
        divider,
      );
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFFB45C04)
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant _TPDiceFortuneSegments oldDelegate) => false;
}

class TPDiceFortuneTitle extends StatelessWidget {
  const TPDiceFortuneTitle({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    image: true,
    label: 'Bonus Fortune Wheel',
    child: const TPImg(name: '${_fortuneArt}title.png', fit: BoxFit.contain),
  );
}

class TPDiceFortuneBackdrop extends StatelessWidget {
  const TPDiceFortuneBackdrop({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Stack(
      fit: StackFit.expand,
      children: [
        const TPImg(name: '${_fortuneArt}background.png'),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00FFFFFF), Colors.white],
                stops: [.67, .86],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: constraints.maxWidth * 94 / 375,
          child: const TPImg(
            name: '${_diceArt}footer_money.png',
            fit: BoxFit.cover,
          ),
        ),
      ],
    ),
  );
}
