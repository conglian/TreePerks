import 'dart:async';

import 'package:flutter/material.dart';

import '../TPTool/TPFonts.dart';
import '../TPTool/TPImg.dart';
import 'TPOnboardingWidgets.dart';

const _tpAsset = 'assets/image/onboarding/11_16/';

class TPOnboardingAdvertiserStep extends StatefulWidget {
  const TPOnboardingAdvertiserStep({super.key, required this.onNext});

  final VoidCallback onNext;

  @override
  State<TPOnboardingAdvertiserStep> createState() => _TPAdvertiserStepState();
}

class _TPAdvertiserStepState extends State<TPOnboardingAdvertiserStep> {
  Timer? _advanceTimer;
  bool _advanced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) != true) {
      _advanceTimer?.cancel();
      _advanceTimer = null;
    } else if (!_advanced) {
      _advanceTimer ??= Timer(const Duration(seconds: 2), () {
        _advanceTimer = null;
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          _advanced = true;
          widget.onNext();
        }
      });
    }
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: 269,
          left: 0,
          right: 0,
          height: 245,
          child: _TPAdvertiserBanner(),
        ),
      ],
    ),
  );
}

class _TPAdvertiserBanner extends StatelessWidget {
  const _TPAdvertiserBanner();

  @override
  Widget build(BuildContext context) {
    const pile = [
      (-5.0, 86.0, 69.0, true),
      (20.0, 109.0, 76.0, true),
      (61.0, 102.0, 76.0, true),
      (92.0, 68.0, 69.0, true),
      (147.0, 109.0, 76.0, false),
      (191.0, 101.0, 52.0, true),
      (216.0, 108.0, 76.0, false),
      (258.0, 77.0, 77.0, true),
      (303.0, 110.0, 76.0, true),
      (309.0, 69.0, 77.0, false),
    ];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned(
          left: 73,
          top: -6,
          width: 244,
          height: 240,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: [Color(0xAEFFDC40), Color(0x00FFDA59)],
                stops: [0, 0.63],
              ),
            ),
          ),
        ),
        const Positioned(
          left: 63,
          top: -5,
          width: 266,
          height: 266,
          child: TPOnboardingArtMotion(
            distance: 0,
            scale: 0.06,
            rotation: 0.12,
            period: Duration(milliseconds: 2600),
            child: TPImg(name: '${_tpAsset}banner_flare.png'),
          ),
        ),
        for (final (left, top, size, mirror) in pile)
          Positioned(
            left: left,
            top: top,
            width: size,
            height: size,
            child: Transform.flip(
              flipX: mirror,
              child: const TPImg(name: '${_tpAsset}money.png'),
            ),
          ),
        const Positioned(
          left: 133,
          top: 0,
          width: 142,
          height: 148,
          child: TPOnboardingArtMotion(
            distance: 7,
            scale: 0.035,
            child: TPImg(name: '${_tpAsset}crown.png'),
          ),
        ),
        const Positioned(
          left: 236,
          top: 32,
          width: 57,
          height: 56,
          child: TPOnboardingArtMotion(
            distance: 8,
            rotation: 0.08,
            period: Duration(milliseconds: 1600),
            child: TPImg(name: '${_tpAsset}money.png'),
          ),
        ),
        const Positioned(
          left: 105,
          top: 11,
          width: 29,
          height: 27,
          child: TPOnboardingArtMotion(
            distance: 5,
            rotation: 0.18,
            period: Duration(milliseconds: 1550),
            child: TPImg(name: '${_tpAsset}money.png'),
          ),
        ),
        const Positioned(
          left: 72,
          top: 46,
          width: 31,
          height: 28,
          child: TPOnboardingArtMotion(
            distance: 4,
            rotation: 0.14,
            period: Duration(milliseconds: 1750),
            child: TPImg(name: '${_tpAsset}money.png'),
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          top: 122,
          height: 113,
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 1,
                width: 375,
                height: 111,
                child: TPImg(name: '${_tpAsset}banner.png'),
              ),
              Positioned(
                left: 0,
                top: -1,
                width: 375,
                height: 6,
                child: TPImg(name: '${_tpAsset}line_top.png'),
              ),
              Positioned(
                left: 0,
                top: 107,
                width: 375,
                height: 6,
                child: TPImg(name: '${_tpAsset}line_top.png'),
              ),
              CustomPaint(painter: _TPBannerPattern()),
              Center(
                child: Text(
                  'The Advertiser Identifies You\nAs A High-Quality User.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: TPFonts.family,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    color: Colors.white,
                    shadows: [
                      Shadow(color: Color(0xFFFF7500), offset: Offset(0, 4)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TPBannerPattern extends CustomPainter {
  const _TPBannerPattern();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x65FFE74B);
    for (var column = 0; column < 10; column++) {
      for (var row = 0; row < 12 - column; row++) {
        canvas.drawCircle(
          Offset(size.width - 3.0 - column * 4, 9.0 + row * 5),
          1.2,
          paint,
        );
      }
    }
    for (var column = 0; column < 9; column++) {
      canvas.drawCircle(Offset(4.0 + column * 5, 8 + column * 1.2), 1.2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TPBannerPattern oldDelegate) => false;
}
