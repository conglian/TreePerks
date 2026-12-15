import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPDialog/TPEventDialogs.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';

void main() {
  testWidgets('The rewarded-ad button shows a tappable AD badge', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TPAppleRewardDialog(
            stage: TPHomeStage.redApple,
            amount: .2,
            collected: 1.2,
            requiresAd: true,
            onContinue: () => taps++,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));
    final badge = find.byType(TPAdBadge);
    final button = find.byKey(const ValueKey('tp-event-milestone-continue'));
    expect(find.text('AD', findRichText: true), findsOneWidget);
    expect(tester.getRect(button).contains(tester.getCenter(badge)), isTrue);
    await tester.tapAt(tester.getCenter(badge));
    expect(taps, 1);
  });

  for (final (stage, amount, collected, index, inset, remainingMessage) in [
    (
      TPHomeStage.redApple,
      .2,
      .2,
      0,
      .034,
      r'9.8 More apples to reach your $100',
    ),
    (
      TPHomeStage.redApple,
      .2,
      7.2,
      0,
      .034,
      r'2.8 More apples to reach your $100',
    ),
    (
      TPHomeStage.redApple,
      2.2,
      3.0,
      2,
      .034,
      r'7 More apples to reach your $100',
    ),
    (
      TPHomeStage.redApple,
      .2,
      9.0,
      0,
      .034,
      r'1 More apple to reach your $100',
    ),
    (TPHomeStage.redApple, .2, 10.0, 0, .034, 'All 10 Red Apples Collected'),
    (
      TPHomeStage.goldApple,
      2.2,
      4.2,
      2,
      .06,
      r'Just 0.8 Golden Apples To Cash Out $100',
    ),
  ]) {
    testWidgets('${stage.name} lights $amount of five apples at $collected', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TPAppleRewardDialog(
              stage: stage,
              amount: amount,
              collected: collected,
              onContinue: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 900));

      final slots = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'tp-apple-reward-slot-',
            ),
      );
      expect(slots, findsNWidgets(5));
      final fill = find.byKey(ValueKey('tp-apple-reward-fill-$index'));
      expect(fill, findsOneWidget);
      final clipper = tester.widget<ClipRect>(fill).clipper!;
      final size = tester.getSize(fill);
      final start = size.width * inset;
      final visibleWidth = size.width - start * 2;
      expect(
        (clipper.getClip(size).right - start) / visibleWidth,
        closeTo(.2, .0001),
      );
      expect(find.text('x$amount', findRichText: true), findsOneWidget);
      expect(find.text(remainingMessage, findRichText: true), findsOneWidget);
      expect(find.byType(TPAdBadge), findsNothing);
    });
  }

  for (final stage in [TPHomeStage.redApple, TPHomeStage.goldApple]) {
    testWidgets('${stage.name} reward rays rotate and the apple breathes', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TPAppleRewardDialog(
              stage: stage,
              amount: 1,
              collected: 2,
              onContinue: () {},
            ),
          ),
        ),
      );
      final rays = find.byKey(const ValueKey('tp-apple-reward-rays-rotation'));
      final apple = find.byKey(const ValueKey('tp-apple-reward-hero-scale'));
      double turns() => tester.widget<RotationTransition>(rays).turns.value;
      double scale() => tester.widget<Transform>(apple).transform.entry(0, 0);

      await tester.pump(const Duration(milliseconds: 1500));
      expect(turns(), closeTo(1 / 6, .001));
      expect(scale(), closeTo(1.06, .001));
      await tester.pump(const Duration(milliseconds: 1500));
      expect(turns(), closeTo(1 / 3, .001));
      expect(scale(), closeTo(1, .001));
      await tester.pump(const Duration(milliseconds: 7500));
      expect(turns(), closeTo(1 / 6, .001));
      expect(scale(), closeTo(1.06, .001));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  testWidgets('Apple rewards respect reduced motion', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: TPAppleRewardDialog(
            stage: TPHomeStage.goldApple,
            amount: 1,
            collected: 2,
            onContinue: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    final rays = tester.widget<RotationTransition>(
      find.byKey(const ValueKey('tp-apple-reward-rays-rotation')),
    );
    final apple = tester.widget<Transform>(
      find.byKey(const ValueKey('tp-apple-reward-hero-scale')),
    );
    expect(rays.turns.value, 0);
    expect(apple.transform.entry(0, 0), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
