import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../TPDialog/TPDialogWidgets.dart';
import '../TPTool/TPDollarBalance.dart';
import '../TPTool/TPFonts.dart';
import '../TPTool/TPImg.dart';
import 'TPOnboardingWidgets.dart';

const _tpNoticeAssets = 'assets/image/onboarding/11_16';

class TPOnboardingWithdrawalNotice extends StatelessWidget {
  const TPOnboardingWithdrawalNotice({
    super.key,
    required this.onNext,
    required this.playerCount,
  });

  final VoidCallback onNext;
  final int playerCount;

  @override
  Widget build(BuildContext context) {
    final notice = Stack(
      children: [
        const Positioned.fill(
          child: TPImg(name: '$_tpNoticeAssets/notice_bg.png'),
        ),
        const Positioned(
          left: 0,
          right: 0,
          top: 14,
          child: Text(
            'Official Notice',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: TPFonts.family,
              color: Colors.black,
              fontSize: 20,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const Positioned(
          left: 23,
          right: 23,
          top: 45,
          child: _TPNoticeDivider(),
        ),
        const Positioned(
          left: 31,
          top: 46,
          width: 286,
          height: 161,
          child: TPOnboardingArtMotion(
            distance: 5,
            scale: .025,
            rotation: .022,
            child: TPImg(name: '$_tpNoticeAssets/lock.png'),
          ),
        ),
        const Positioned(
          left: 18,
          right: 18,
          top: 216,
          child: Text(
            'Withdrawal Access\nUnlocked',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: TPFonts.family,
              color: Color(0xFF030C47),
              fontSize: 24,
              height: 1.15,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const Positioned(
          left: 35,
          right: 35,
          top: 281,
          child: Text(
            'Your account has passed the security verification and is now eligible for withdrawal.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: TPFonts.family,
              color: Color(0xFF3F4769),
              fontSize: 12,
              height: 1.16,
            ),
          ),
        ),
        const Positioned(
          left: 33,
          top: 320,
          width: 282,
          height: 64,
          child: _TPNoticeEarnings(),
        ),
        Positioned(
          left: 41,
          right: 30,
          top: 394,
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text:
                      'Keep going!\nAnswer a few more quizzes correctly.\nPass ',
                ),
                TextSpan(
                  text: NumberFormat.decimalPattern(
                    'en_US',
                  ).format(playerCount),
                  style: const TextStyle(
                    color: Color(0xFF0B53FE),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const TextSpan(text: ' users and get '),
                const TextSpan(
                  text: r'$100',
                  style: TextStyle(
                    color: Color(0xFF0AA212),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const TextSpan(text: ' instantly.'),
              ],
            ),
            style: const TextStyle(
              fontFamily: TPFonts.family,
              color: Color(0xFF3A4068),
              fontSize: 14,
              height: 1.18,
            ),
          ),
        ),
        const Positioned(
          left: 23,
          right: 23,
          top: 458,
          child: _TPNoticeDivider(),
        ),
        Positioned(
          left: 57,
          top: 472,
          width: 235,
          height: 55,
          child: TPDialogButton(
            key: const ValueKey('tp-onboarding-next-13'),
            label: 'Earn Now',
            labelSize: 22,
            style: TPDialogButtonStyle.glossyBlue,
            onPressed: onNext,
          ),
        ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 14,
          top: 154,
          width: 346,
          height: 542,
          child: MediaQuery.disableAnimationsOf(context)
              ? notice
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  child: notice,
                  builder: (context, value, child) => Transform.translate(
                    offset: Offset(0, 10 * (1 - value)),
                    child: Opacity(opacity: value, child: child),
                  ),
                ),
        ),
      ],
    );
  }
}

class _TPNoticeEarnings extends StatelessWidget {
  const _TPNoticeEarnings();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFC5E8FF)),
      gradient: const LinearGradient(
        colors: [Color(0xFFE4F3FA), Colors.white, Color(0xFFE4F3FA)],
      ),
    ),
    child: const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Current Earnings',
          style: TextStyle(
            fontFamily: TPFonts.family,
            fontSize: 12,
            color: Color(0xFF0651B1),
            fontWeight: FontWeight.w500,
          ),
        ),
        TPDollarBalance(
          style: TextStyle(
            fontFamily: TPFonts.family,
            color: Color(0xFF0AA212),
            fontSize: 32,
            height: 1.13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

class _TPNoticeDivider extends StatelessWidget {
  const _TPNoticeDivider();

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 1, child: CustomPaint(painter: _TPNoticeDashes()));
}

class _TPNoticeDashes extends CustomPainter {
  const _TPNoticeDashes();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFA7B9C8);
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, .5),
        Offset(math.min(x + 4, size.width), .5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_TPNoticeDashes oldDelegate) => false;
}
