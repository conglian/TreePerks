import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPDialog/TPEventDialogs.dart';
import 'package:treeperks/TPDialog/TPQuizDialogs.dart';
import 'package:treeperks/TPMainVC/TPQuizPage.dart';
import 'package:treeperks/TPTool/TPDiceProgress.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';
import 'package:treeperks/TPTool/TPImg.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';
import 'package:treeperks/TPTool/TPQuizQuestionBank.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'Dice keeps the cursor and guarantees a wheel on the third throw',
    () async {
      final progress = TPDiceProgress();
      await progress.load();
      expect(progress.throwsLeft, 3);
      expect(progress.position, 0);

      final first = await progress.roll(3, random: _FixedRandom(1));
      expect((first!.position, first.face, first.destination), (0, 2, 2));
      final second = await progress.roll(3, random: _FixedRandom(0));
      expect((second!.position, second.face, second.destination), (2, 1, 3));
      expect(progress.wheelSymbols, 0);

      final restored = TPDiceProgress();
      await restored.load();
      expect(restored.throwsLeft, 1);
      expect(restored.position, 3);
      final third = await restored.roll(3, random: _FixedRandom(0));
      expect((third!.position, third.face, third.destination), (3, 2, 5));
      expect(third.landedOnWheel, isTrue);
      expect(restored.wheelSymbols, 1);
      expect(restored.throwsLeft, 0);
      expect(await restored.roll(3), isNull);
    },
  );

  test(
    'Wheel settlement does not overwrite a concurrently earned quiz die',
    () async {
      final beforeRestart = TPDiceProgress();
      await beforeRestart.recordCorrectAnswer();
      await beforeRestart.recordCorrectAnswer();

      final progress = TPDiceProgress();
      expect(
        (await progress.roll(1, random: _FixedRandom(0)))?.landedOnWheel,
        isTrue,
      );
      expect(await progress.roll(1), isNull);
      expect(await progress.settleWheel(1, (_, _) async => false), isFalse);
      expect(progress.wheelSymbols, 1);

      final entered = Completer<void>();
      final canCommit = Completer<void>();
      final preferences = await SharedPreferences.getInstance();
      final wheel = progress.settleWheel(1, (key, updated) async {
        entered.complete();
        await canCommit.future;
        return preferences.setStringList(key, updated);
      });
      await entered.future;
      final answer = progress.recordCorrectAnswer();
      canCommit.complete();
      expect(await wheel, isTrue);
      await answer;
      expect(progress.throwsLeft, 3);
      expect(progress.quizCorrectAnswers, 3);
      expect(progress.wheelSymbols, 0);
      expect(progress.position, 1);
      expect(
        await progress.settleWheel(
          1,
          (_, _) async => throw StateError('duplicate'),
        ),
        isFalse,
      );
    },
  );

  test(
    'A pending reward journal restores the wheel settlement only once',
    () async {
      const journalKey = 'tp_home_pending_bubble_claim';
      SharedPreferences.setMockInitialValues({
        TPDiceProgress.storageKey: ['0', '5', '3', '0', '1'],
        'tp_dolas_number': 24.0,
        journalKey: jsonEncode({
          TPDiceProgress.storageKey: ['0', '5', '0', '0', '1'],
          'tp_dolas_number': 34.0,
        }),
      });

      final progress = TPDiceProgress();
      await progress.load();
      final preferences = await SharedPreferences.getInstance();
      expect(progress.position, 5);
      expect(progress.wheelSymbols, 0);
      expect(preferences.getDouble('tp_dolas_number'), 34.0);
      expect(preferences.containsKey(journalKey), isFalse);
      expect(
        await progress.settleWheel(
          3,
          (_, _) async => throw StateError('duplicate'),
        ),
        isFalse,
      );
    },
  );

  test('A saved partial quiz set still counts toward the next die', () async {
    SharedPreferences.setMockInitialValues({
      TPDiceProgress.storageKey: ['1', '9', '2', '1', '2'],
    });
    final progress = TPDiceProgress();
    await progress.load();
    expect(progress.quizCorrectAnswers, 2);
    expect(progress.throwsLeft, 1);

    await progress.recordCorrectAnswer();
    final restored = TPDiceProgress();
    await restored.load();
    expect(restored.quizCorrectAnswers, 3);
    expect(restored.throwsLeft, 2);
    expect(restored.position, 9);
    expect(restored.wheelSymbols, 2);
  });

  testWidgets(
    'Quiz counts correct answers through nine and awards a die at each milestone',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final bank = TPQuizQuestionBank.decode(
        Uint8List.sublistView(await rootBundle.load(TPQuizQuestionBank.asset)),
      );
      final progress = TPDiceProgress.instance;
      await progress.load();
      var diceOpened = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TPQuizPage(onDice: () => diceOpened++)),
        ),
      );
      await tester.pumpAndSettle();

      final progressLabel = find.byKey(const ValueKey('tp-quiz-dice-progress'));
      void expectProgress(String label) {
        expect(
          find.descendant(
            of: progressLabel,
            matching: find.text(label, findRichText: true),
            matchRoot: true,
          ),
          findsOneWidget,
        );
      }

      void expectMarkers(List<String> labels) {
        late final Stack track;
        tester.element(progressLabel).visitAncestorElements((element) {
          final widget = element.widget;
          if (widget is! Stack) return true;
          track = widget;
          return false;
        });
        for (final label in labels) {
          expect(
            find.descendant(
              of: find.byWidget(track),
              matching: find.text(label, findRichText: true),
            ),
            findsOneWidget,
          );
        }
      }

      expectProgress('0/3');
      expectMarkers(['3', '6', '9']);
      final diceGuide = find.byKey(const ValueKey('tp-quiz-dice-guide'));
      final claim = find.byKey(const ValueKey('tp-quiz-dialog-claim'));
      final answerHint = find.byKey(const ValueKey('tp-quiz-answer-hint'));
      expect(diceGuide, findsNothing);
      const steps = [
        (false, 0, 3, '0/3'),
        (true, 1, 3, '1/3'),
        (true, 2, 3, '2/3'),
        (true, 3, 4, '3/6'),
        (false, 3, 4, '3/6'),
        (true, 4, 4, '4/6'),
        (true, 5, 4, '5/6'),
        (true, 6, 5, '6/9'),
        (true, 7, 5, '7/9'),
        (true, 8, 5, '8/9'),
        (true, 9, 6, '9/12'),
      ];
      var questionIndex = 0;
      for (final (isCorrect, total, dice, label) in steps) {
        final correct = bank[questionIndex].correctIndex;
        final choice = isCorrect ? correct : 1 - correct;
        await tester.tap(
          find.byKey(ValueKey('tp-quiz-answer-${choice == 0 ? 'a' : 'b'}')),
        );
        await tester.pumpAndSettle();
        expect(progress.quizCorrectAnswers, total);
        expect(progress.throwsLeft, dice);
        expectProgress(label);
        if (isCorrect) {
          expect(claim, findsOneWidget);
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await tester.pumpAndSettle();
          if (total % 3 == 0) expect(diceGuide, findsOneWidget);
        } else {
          expect(claim, findsNothing);
          expect(answerHint, findsNothing);
          await tester.pump(const Duration(seconds: 1));
        }
        questionIndex++;
      }
      expectMarkers(['12', '15', '18']);
      final restored = TPDiceProgress();
      await restored.load();
      expect(restored.quizCorrectAnswers, 9);
      expect(restored.throwsLeft, 6);
      await tester.tap(diceGuide);
      expect(diceOpened, 1);
    },
  );

  for (final (stage, level, cash, startingApples, minPrize, maxPrize) in [
    (TPHomeStage.cash, 0, 20.0, 0.0, 8.0, 12.0),
    (TPHomeStage.redApple, 1, 99.0, 0.0, 3.0, 3.0),
    (TPHomeStage.goldApple, 2, 99.0, 0.0, 1.0, 1.0),
    (TPHomeStage.redApple, 1, 99.0, 10.0, .10, .20),
    (TPHomeStage.goldApple, 2, 99.0, 5.0, .05, .10),
  ]) {
    testWidgets(
      'Quiz claims the shown ${stage.name} reward with $startingApples apples',
      (tester) async {
        final local = TPLocalProvider.instance;
        SharedPreferences.setMockInitialValues({
          local.tp_dolas_numberName: cash,
          local.tp_pig_levelName: level,
          local.tp_pig_level_indexName: startingApples,
        });
        final preferences = await SharedPreferences.getInstance();
        local.restoreDollarBalance(preferences);
        local.restoreTreeLevel(preferences);
        final bank = TPQuizQuestionBank.decode(
          Uint8List.sublistView(
            await rootBundle.load(TPQuizQuestionBank.asset),
          ),
        );
        await tester.binding.setSurfaceSize(const Size(375, 812));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: TPQuizPage())),
        );
        await tester.pumpAndSettle();

        final option = bank.first.correctIndex == 0 ? 'a' : 'b';
        await tester.tap(find.byKey(ValueKey('tp-quiz-answer-$option')));
        if (stage.isApple) {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 850));
        } else {
          await tester.pumpAndSettle();
        }
        final cashReward = find.byType(TPQuizDialog);
        final appleReward = find.byType(TPAppleRewardDialog);
        final reward = stage.isApple ? appleReward : cashReward;
        final offer = stage.isApple
            ? tester.widget<TPAppleRewardDialog>(reward).amount
            : tester.widget<TPQuizDialog>(reward).rewardAmount;
        expect(offer, inInclusiveRange(minPrize, maxPrize));
        final appleCount = stage.isApple && startingApples == 0
            ? offer
            : startingApples;
        final Finder claim;
        if (stage.isApple) {
          expect(cashReward, findsNothing);
          final popup = tester.widget<TPAppleRewardDialog>(reward);
          final atRedCap =
              stage == TPHomeStage.redApple &&
              appleCount == TPHomeProgress.redAppleGoal;
          expect(popup.stage, stage);
          expect(popup.collected, appleCount);
          expect(popup.requiresAd, atRedCap);
          expect(
            preferences.getDouble(local.tp_pig_level_indexName),
            appleCount,
          );
          claim = find.descendant(
            of: appleReward,
            matching: atRedCap
                ? find.byType(TPDialogCloseButton)
                : find.text('Continue', findRichText: true),
          );
        } else {
          expect(appleReward, findsNothing);
          expect(
            find.byKey(const ValueKey('tp-quiz-reward-bulletin')),
            findsOneWidget,
          );
          expect(
            find.text('Sample player activity', findRichText: true),
            findsOneWidget,
          );
          const prefixes = [
            'Just started',
            'A few videos',
            'Only been playing',
            'First day',
            'A couple of ads',
          ];
          List<({String avatar, String message})> visibleSamples() => [
            for (var index = 0; index < 3; index++)
              sampleFromRow(tester, index),
          ];

          final samples = visibleSamples();
          expect(samples.map((sample) => sample.avatar).toSet(), hasLength(3));
          for (final sample in samples) {
            expect(
              sample.avatar,
              matches(r'^assets/image/rank_avatars/tp_rank_avatar_\d{2}\.png$'),
            );
            expect(prefixes.any(sample.message.startsWith), isTrue);
            expect(sample.message, isNot(contains('**')));
          }
          await tester.pump(const Duration(seconds: 4));
          await tester.pumpAndSettle();
          expect(visibleSamples().take(2), samples.skip(1));
          expect(local.tp_pig_level_index, startingApples);
          claim = find.byKey(const ValueKey('tp-quiz-dialog-claim'));
        }
        expect(local.tp_dolas_number, cash);

        await tester.tap(claim);
        await tester.pumpAndSettle();
        expect(reward, findsNothing);
        expect(find.text(bank[1].prompt), findsOneWidget);
        expect(
          local.tp_dolas_number,
          closeTo(stage == TPHomeStage.cash ? cash + offer : cash, 0.001),
        );
        expect(local.tp_pig_level_index, appleCount);
        expect(preferences.getDouble(local.tp_pig_level_indexName), appleCount);
      },
    );
  }

  testWidgets('Onboarding Quiz previews keep their dice inventory', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TPDiceProgress.storageKey: ['0', '0', '0', '0', '2'],
    });
    final progress = TPDiceProgress.instance;
    await progress.load();
    expect(progress.throwsLeft, 0);

    final bank = TPQuizQuestionBank.decode(
      Uint8List.sublistView(await rootBundle.load(TPQuizQuestionBank.asset)),
    );
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TPQuizPage(earnsDice: false))),
    );
    await tester.pumpAndSettle();
    final answer = bank.first.correctIndex == 0 ? 'a' : 'b';
    await tester.tap(find.byKey(ValueKey('tp-quiz-answer-$answer')));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(progress.throwsLeft, 0);
    expect(progress.quizCorrectAnswers, 2);
  });
}

({String avatar, String message}) sampleFromRow(
  WidgetTester tester,
  int index,
) {
  final row = find.byKey(ValueKey('tp-quiz-reward-bulletin-$index'));
  final avatar = tester.widget<TPImg>(
    find.descendant(of: row, matching: find.byType(TPImg)),
  );
  final text = tester.widget<RichText>(
    find.descendant(of: row, matching: find.byType(RichText)),
  );
  return (avatar: avatar.name, message: text.text.toPlainText());
}

class _FixedRandom implements Random {
  const _FixedRandom(this.index);

  final int index;

  @override
  int nextInt(int max) {
    expect(index, inInclusiveRange(0, max - 1));
    return index;
  }

  @override
  bool nextBool() => throw UnsupportedError('Dice only uses nextInt');

  @override
  double nextDouble() => throw UnsupportedError('Dice only uses nextInt');
}
