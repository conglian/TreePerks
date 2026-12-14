import 'package:flutter/material.dart';

import '../TPTool/TPImg.dart';

/// Uses the glossy game die as the body for all six possible results.
class TPDiceArtwork extends StatelessWidget {
  const TPDiceArtwork({super.key, required this.face})
    : assert(face >= 1 && face <= 6);

  final int face;

  @override
  Widget build(BuildContext context) => FittedBox(
    child: SizedBox(
      width: 369,
      height: 396,
      child: CustomPaint(
        foregroundPainter: face == 1 ? null : _TPDicePips(face),
        child: const TPImg(name: 'assets/image/dice/tp_dice_roll_die.png'),
      ),
    ),
  );
}

class _TPDicePips extends CustomPainter {
  const _TPDicePips(this.face);

  static const _first = .24;
  static const _last = .76;
  static const _four = [
    Offset(_first, _first),
    Offset(_first, _last),
    Offset(_last, _first),
    Offset(_last, _last),
  ];
  static const _topDots = [
    [Offset(_first, _last), Offset(_last, _first)],
    [Offset(_first, _last), Offset(.5, .5), Offset(_last, _first)],
    _four,
    [..._four, Offset(.5, .5)],
    [..._four, Offset(_first, .5), Offset(_last, .5)],
  ];

  static const _sidePipSize = Size(25, 30);
  static const _rightPip = Offset(255, 235);
  final int face;

  @override
  void paint(Canvas canvas, Size size) {
    _blendSurface(
      canvas,
      const Offset(184, 101),
      const Size(101, 70),
      const Color(0xFFF9F8FA),
    );

    // Adjust the side faces as the die turns so its result appears only on top.
    switch (face) {
      case 2 || 4 || 5:
        _blendSurface(
          canvas,
          const Offset(290, 173),
          const Size(56, 67),
          const Color(0xFFA0B3D3),
        );
        _blendSurface(
          canvas,
          const Offset(222, 292),
          const Size(56, 68),
          const Color(0xFF96B9E0),
        );
        _drawPip(canvas, _rightPip, const Size(31, 46), angle: .52, red: true);
      case 3:
        _blendSurface(
          canvas,
          _rightPip,
          const Size(56, 67),
          const Color(0xFF9BB6DB),
        );
        _drawPip(canvas, const Offset(76, 207), _sidePipSize, angle: -.46);
        _drawPip(canvas, const Offset(137, 247), _sidePipSize, angle: -.42);
    }
    if (face == 4 || face == 6) {
      _blendSurface(
        canvas,
        const Offset(138, 210),
        const Size(53, 65),
        const Color(0xFFCFD6E8),
      );
      _blendSurface(
        canvas,
        const Offset(75, 246),
        const Size(53, 65),
        const Color(0xFFC8D5EB),
      );
    }

    for (final pip in _topDots[face - 2]) {
      final center = Offset(
        184 + 94 * (pip.dx - pip.dy),
        103 + 56 * (pip.dx + pip.dy - 1),
      );
      _drawPip(
        canvas,
        center,
        face == 6 ? const Size(31, 21) : const Size(41, 27),
      );
    }
  }

  void _blendSurface(Canvas canvas, Offset center, Size size, Color color) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(size.width / 2, size.height / 2);
    const unitCircle = Rect.fromLTRB(-1, -1, 1, 1);
    canvas.drawOval(
      unitCircle,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color, color.withAlpha(0)],
          stops: const [0, .79, 1],
        ).createShader(unitCircle),
    );
    canvas.restore();
  }

  void _drawPip(
    Canvas canvas,
    Offset center,
    Size size, {
    double angle = 0,
    bool red = false,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final pip = Rect.fromCenter(
      center: Offset.zero,
      width: size.width,
      height: size.height,
    );
    canvas.drawOval(pip.inflate(1.8), Paint()..color = const Color(0xFFD9E3F5));
    canvas.drawOval(
      pip,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: red
              ? const [Color(0xFF950906), Color(0xFFF32A21), Color(0xFFAA0606)]
              : const [Color(0xFF070D20), Color(0xFF111F43), Color(0xFF49699B)],
          stops: const [0, .63, 1],
        ).createShader(pip),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * .21, size.height * .17),
        width: size.width * .13,
        height: size.height * .17,
      ),
      Paint()..color = red ? const Color(0xDFFFFFFF) : const Color(0x6A92B6E6),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TPDicePips oldDelegate) =>
      oldDelegate.face != face;
}
