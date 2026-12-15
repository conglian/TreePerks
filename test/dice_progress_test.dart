import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPDialog/TPQuizDialogs.dart';
import 'package:treeperks/TPDialog/TPRewardDialogs.dart';
import 'package:treeperks/TPMainVC/TPQuizPage.dart';
import 'package:treeperks/TPTool/TPAdManger.dart';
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
      final local = TPLocalProvider.instance;
      final preferences = await SharedPreferences.getInstance();
      await preferences.setDouble(local.tp_dolas_numberName, 20);
      local.restoreDollarBalance(preferences);
      local.restoreTreeLevel(preferences);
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
      final firstDiceGuide = find.byKey(
        const ValueKey('tp-quiz-first-dice-guide'),
      );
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
        expect(claim, findsOneWidget);
        expect(answerHint, findsNothing);
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
        if (isCorrect && total == TPDiceProgress.correctAnswersPerThrow) {
          expect(firstDiceGuide, findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        expect(firstDiceGuide, findsNothing);
        if (isCorrect && total % 3 == 0) expect(diceGuide, findsOneWidget);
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
      'Quiz grants the shown ${stage.name} offer at $startingApples after the ad',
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
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final rewardAdEvent = await _prepareQuizRewardAd(tester);
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: TPQuizPage())),
        );
        await tester.pumpAndSettle();

        final selected = stage.isApple
            ? 1 - bank.first.correctIndex
            : bank.first.correctIndex;
        final option = selected == 0 ? 'a' : 'b';
        await tester.tap(find.byKey(ValueKey('tp-quiz-answer-$option')));
        await tester.pumpAndSettle();
        final reward = find.byType(TPQuizDialog);
        final animation = find.byType(TPEarningsAnimation);
        final popup = tester.widget<TPQuizDialog>(reward);
        expect(popup.kind, TPQuizDialogKind.rewards);
        expect(popup.rewardStage, stage);
        final offer = popup.rewardAmount;
        expect(offer, inInclusiveRange(minPrize, maxPrize));
        expect(
          find.descendant(of: reward, matching: find.byType(TPAdBadge)),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tp-quiz-reward-close')),
          findsOneWidget,
        );
        expect(animation, findsNothing);
        final appleCount = stage.isApple && startingApples == 0
            ? offer
            : startingApples;
        expect(
          find.byKey(const ValueKey('tp-quiz-reward-bulletin')),
          findsOneWidget,
        );
        final prefixes = switch (stage) {
          TPHomeStage.cash => const [
            'Just started',
            'A few videos',
            'Only been playing',
            'First day',
            'A couple of ads',
          ],
          TPHomeStage.redApple || TPHomeStage.withdrawal => const [
            'Almost there',
            'Almost ready',
            'So close',
            r'$3.69',
            'Nearly at',
          ],
          TPHomeStage.goldApple => const [
            'Payout received',
            'Just withdrew',
            'My cashout',
            r'$200',
            'Withdrawal complete',
            'Got my payout',
            'Successfully withdrew',
            'Payout confirmed',
          ],
        };
        final samples = [
          for (var index = 0; index < 2; index++) sampleFromRow(tester, index),
        ];
        expect(samples.map((sample) => sample.avatar).toSet(), hasLength(2));
        for (final sample in samples) {
          expect(
            sample.avatar,
            matches(r'^assets/image/rank_avatars/tp_rank_avatar_\d{2}\.png$'),
          );
          expect(prefixes.any(sample.message.startsWith), isTrue);
          expect(sample.message, isNot(contains('**')));
        }
        expect(local.tp_pig_level_index, startingApples);
        expect(local.tp_dolas_number, cash);

        final claim = find.byKey(const ValueKey('tp-quiz-dialog-claim'));
        await tester.tap(claim);
        await tester.pump();
        await tester.pump();
        if (!TPPigAds().skipAd) {
          expect(reward, findsOneWidget);
          expect(animation, findsNothing);
          expect(local.tp_pig_level_index, startingApples);
          expect(local.tp_dolas_number, cash);
          await rewardAdEvent('Hidden');
          await tester.pump();
        }
        final payout = tester.widget<TPEarningsAnimation>(animation);
        expect(payout.appleAsset, TPHomeProgress.appleAsset(stage));
        expect(payout.rewardLabel, TPHomeProgress.rewardLabel(stage, offer));
        expect(find.text(bank.first.prompt), findsOneWidget);
        expect(
          local.tp_dolas_number,
          closeTo(stage == TPHomeStage.cash ? cash + offer : cash, 0.001),
        );
        expect(local.tp_pig_level_index, appleCount);
        expect(preferences.getDouble(local.tp_pig_level_indexName), appleCount);
        await tester.pumpAndSettle();
        expect(reward, findsNothing);
        expect(animation, findsNothing);
        expect(find.text(bank[1].prompt), findsOneWidget);
      },
    );
  }

  testWidgets('Both Quiz reward bulletin rows scroll horizontally', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TPQuizDialog(
            kind: TPQuizDialogKind.rewards,
            rewardStage: TPHomeStage.cash,
            rewardAmount: 10,
            onClose: () {},
          ),
        ),
      ),
    );

    Finder visibleMessage(int lane) {
      final row = find.byKey(ValueKey('tp-quiz-reward-bulletin-$lane'));
      final viewport = tester.getRect(row);
      final flights = tester.widgetList(
        find.descendant(
          of: row,
          matching: find.byWidgetPredicate((widget) {
            final key = widget.key;
            return key is ValueKey<String> &&
                key.value.startsWith('tp-quiz-reward-bulletin-flight-$lane-');
          }),
        ),
      );
      return flights
          .map(
            (flight) => find.descendant(
              of: find.byKey(flight.key!),
              matching: find.byType(RichText),
            ),
          )
          .firstWhere((message) {
            final bounds = tester.getRect(message);
            return bounds.overlaps(viewport) &&
                bounds.left < viewport.center.dx;
          });
    }

    final messages = [visibleMessage(0), visibleMessage(1)];
    final initial = messages.map(tester.getCenter).toList();
    await tester.pump(const Duration(milliseconds: 250));
    for (final (index, message) in messages.indexed) {
      final moved = tester.getCenter(message);
      expect(moved.dx, greaterThan(initial[index].dx));
      expect(moved.dy, closeTo(initial[index].dy, .01));
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });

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

Future<Future<void> Function(String)> _prepareQuizRewardAd(
  WidgetTester tester,
) async {
  final ads = TPPigAds();
  if (ads.skipAd) return (_) async {};

  final messenger = tester.binding.defaultBinaryMessenger;
  const cloudX = MethodChannel('cloudx_flutter_sdk');
  const connectivity = MethodChannel('dev.fluttercommunity.plus/connectivity');
  messenger.setMockMethodCallHandler(connectivity, (_) async => 'wifi');
  messenger.setMockMethodCallHandler(cloudX, (call) async {
    return switch (call.method) {
      'isInitialized' => false,
      'initialize' => {'success': true},
      'isRewardedReady' => true,
      'loadRewarded' || 'showRewarded' => null,
      _ => throw MissingPluginException(call.method),
    };
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(cloudX, null);
    messenger.setMockMethodCallHandler(connectivity, null);
  });
  expect((await CloudX.initialize(appKey: 'test')).success, isTrue);
  ads.preloadForLaunch('cloudx', interstitial: false);
  final unit = ads.psPigAdModel!.rv
      .firstWhere((unit) => unit.platform == 'cloudx')
      .unitId;

  Future<void> sendEvent(String event) async {
    await messenger.handlePlatformMessage(
      cloudX.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('OnRewarded${event}Event', {
          'adUnitId': unit,
          'ad': {
            'adUnitId': unit,
            'adFormat': 'rewarded',
            'networkName': 'mock',
            'revenue': 0.01,
          },
        }),
      ),
      (_) {},
    );
    await tester.pump();
  }

  await sendEvent('Loaded');
  return sendEvent;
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
