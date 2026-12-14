import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:treeperks/TPBase/TPLaunchController.dart';

void main() {
  testWidgets('Launch countdown completes after 10 seconds', (tester) async {
    final controller = TPLaunchController(vsync: tester);
    addTearDown(controller.dispose);
    controller.forward();
    await tester.pump();

    const halfway = Duration(seconds: 5);
    await tester.pump(halfway);
    expect(controller.value, closeTo(0.5, 0.001));
    expect(controller.status, AnimationStatus.forward);

    await tester.pump(halfway - const Duration(milliseconds: 1));
    expect(controller.isCompleted, isFalse);

    await tester.pump(const Duration(milliseconds: 1));
    expect(controller.value, 1);

    // Animation completion is reported on the following rendered frame.
    await tester.pump(const Duration(milliseconds: 16));
    expect(controller.status, AnimationStatus.completed);
  });
}
