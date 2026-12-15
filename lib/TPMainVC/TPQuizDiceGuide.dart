import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../TPDialog/TPDialogWidgets.dart';
import '../TPTool/TPFonts.dart';
import '../TPTool/TPImg.dart';

/// Highlights the quiz dice milestones in the root overlay's coordinates.
Future<bool?> showTPQuizDiceGuide(
  BuildContext context, {
  required Rect progressBounds,
}) => showGeneralDialog<bool>(
  context: context,
  barrierColor: Colors.transparent,
  transitionDuration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 180),
  pageBuilder: (dialogContext, _, _) => _TPQuizDiceGuide(
    progressBounds: progressBounds,
    onContinue: () {
      if (ModalRoute.of(dialogContext)?.isCurrent == true) {
        Navigator.of(dialogContext).pop(true);
      }
    },
  ),
);

class _TPQuizDiceGuide extends StatelessWidget {
  const _TPQuizDiceGuide({
    required this.progressBounds,
    required this.onContinue,
  });

  static const _panelSize = Size(330, 172);
  final Rect progressBounds;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        label: 'Open Lucky Dice',
        button: true,
        onTap: onContinue,
        child: GestureDetector(
          key: const ValueKey('tp-quiz-first-dice-guide'),
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onContinue,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final viewport = Offset.zero & constraints.biggest;
              final safe = padding.deflateRect(viewport).deflate(12);
              if (safe.isEmpty) return const SizedBox.expand();

              final highlight = progressBounds.intersect(viewport);
              final below = safe.bottom - highlight.bottom - 22;
              final above = highlight.top - safe.top - 22;
              final useBelow = below >= _panelSize.height || below >= above;
              final availableHeight = useBelow ? below : above;
              final panelHeight = math.min(
                safe.height,
                availableHeight.clamp(
                  _panelSize.height * .75,
                  _panelSize.height,
                ),
              );
              final panelWidth = math.min(safe.width, _panelSize.width);
              final preferredTop = highlight.isEmpty
                  ? safe.center.dy - panelHeight / 2
                  : useBelow
                  ? highlight.bottom + 22
                  : highlight.top - panelHeight - 22;
              final panelTop = preferredTop.clamp(
                safe.top,
                safe.bottom - panelHeight,
              );

              final handWidth = math.min(safe.width, 57.0);
              final handHeight = math.min(safe.height, handWidth * 154 / 173);
              final handLeft = progressBounds.left + progressBounds.width * .16;
              final handTop = progressBounds.top + progressBounds.height * .42;

              return Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(painter: _TPQuizDiceScrim(highlight)),
                  if (!highlight.isEmpty)
                    Positioned(
                      left: handLeft.clamp(safe.left, safe.right - handWidth),
                      top: handTop.clamp(safe.top, safe.bottom - handHeight),
                      width: handWidth,
                      height: handHeight,
                      child: ExcludeSemantics(
                        child: TPDialogTapHint(
                          delay: Duration.zero,
                          builder: (context, pressure) => Transform.translate(
                            offset: Offset(-6 * pressure, -5 * pressure),
                            child: const TPImg(
                              name: 'assets/image/onboarding/11_16/hand.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: safe.center.dx - panelWidth / 2,
                    top: panelTop,
                    width: panelWidth,
                    height: panelHeight,
                    child: FittedBox(
                      child: SizedBox.fromSize(
                        size: _panelSize,
                        child: const _TPQuizDiceCoach(),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TPQuizDiceScrim extends CustomPainter {
  const _TPQuizDiceScrim(this.highlight);

  final Rect highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    if (!highlight.isEmpty) {
      path.addRRect(
        RRect.fromRectAndRadius(highlight, const Radius.circular(19)),
      );
    }
    canvas.drawPath(path, Paint()..color = const Color(0xBF000000));
  }

  @override
  bool shouldRepaint(_TPQuizDiceScrim oldDelegate) =>
      oldDelegate.highlight != highlight;
}

class _TPQuizDiceCoach extends StatelessWidget {
  const _TPQuizDiceCoach();

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.topCenter,
    children: [
      const Positioned.fill(
        top: 19,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(24)),
            gradient: LinearGradient(
              colors: [Color(0xFF2110CF), Color(0xFF3200F2)],
            ),
          ),
        ),
      ),
      const Positioned.fill(
        top: 29,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0xFFF2F3F8),
            borderRadius: BorderRadius.all(Radius.circular(24)),
          ),
        ),
      ),
      const Positioned(
        top: 0,
        child: ExcludeSemantics(
          child: TPImg(
            name: 'assets/image/onboarding/11_16/avatar.png',
            size: 67,
          ),
        ),
      ),
      Positioned(
        left: 24,
        right: 24,
        top: 75,
        bottom: 12,
        child: FittedBox(
          alignment: Alignment.topLeft,
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 282,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'More ways to earn money Just for you.',
                  style: TextStyle(
                    color: Colors.black,
                    fontFamily: TPFonts.family,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 9),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Use your '),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Semantics(
                          label: 'die',
                          child: const TPImg(
                            name: 'assets/image/quiz/tp_quiz_milestone.png',
                            size: 19,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      const TextSpan(
                        text:
                            ' to unlock extra progress and reach your cashout faster.',
                      ),
                    ],
                  ),
                  style: const TextStyle(
                    color: Colors.black,
                    fontFamily: TPFonts.family,
                    fontSize: 14,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
