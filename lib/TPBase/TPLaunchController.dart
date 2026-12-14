import 'package:flutter/animation.dart';

/// Shared launch timing; accessibility animation settings must not shorten it.
class TPLaunchController extends AnimationController {
  static const countdownDuration = Duration(seconds: 10);

  TPLaunchController({required super.vsync})
    : super(
        duration: countdownDuration,
        animationBehavior: AnimationBehavior.preserve,
      );
}
