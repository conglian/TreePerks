import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPBase/TPLaunchController.dart';
import 'package:treeperks/TPBase/TPTabBar.dart';
import 'package:treeperks/TPDialog/TPAccountDialogs.dart';
import 'package:treeperks/TPDialog/TPDiceDialogs.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPDialog/TPEventDialogs.dart';
import 'package:treeperks/TPDialog/TPQuizDialogs.dart';
import 'package:treeperks/TPDialog/TPRewardDialogs.dart';
import 'package:treeperks/TPGuide/TPOnboardingFlow.dart';
import 'package:treeperks/TPGuide/TPOnboardingManager.dart';
import 'package:treeperks/TPGuide/TPOnboardingSteps01To05.dart';
import 'package:treeperks/TPMainVC/TPCashPage.dart';
import 'package:treeperks/TPMainVC/TPDicePage.dart';
import 'package:treeperks/TPMainVC/TPHomePage.dart';
import 'package:treeperks/TPMainVC/TPHomeTree.dart';
import 'package:treeperks/TPMainVC/TPQuizPage.dart';
import 'package:treeperks/TPMainVC/TPQuizPageBulletin.dart';
import 'package:treeperks/TPTool/TPAdManger.dart';
import 'package:treeperks/TPTool/TPDailyCheckIn.dart';
import 'package:treeperks/TPTool/TPDiceProgress.dart';
import 'package:treeperks/TPTool/TPFKManger.dart';
import 'package:treeperks/TPTool/TPGameProgress.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';
import 'package:treeperks/TPTool/TPImg.dart';
import 'package:treeperks/TPTool/TPInstallPlayerId.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';
import 'package:treeperks/TPTool/TPPaymentConfig.dart';
import 'package:treeperks/TPTool/TPQuizQuestionBank.dart';
import 'package:treeperks/TPTool/TPRankData.dart';
import 'package:treeperks/TPTool/TPText.dart';
import 'package:treeperks/main.dart';

final _launchLoading = find.byKey(const ValueKey('tp-launch-loading-label'));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  var rewardAdShows = 0;
  var rewardedAdReady = true;
  var connectivity = 'wifi';
  setUp(() {
    rewardAdShows = 0;
    rewardedAdReady = true;
    connectivity = 'wifi';
    SharedPreferences.setMockInitialValues({});
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('cloudx_flutter_sdk'),
      (call) async {
        if (call.method == 'showRewarded') {
          rewardAdShows++;
          return null;
        }
        return switch (call.method) {
          'isInitialized' => false,
          'initialize' => {'success': true},
          'loadInterstitial' || 'loadRewarded' => null,
          'isRewardedReady' => rewardedAdReady,
          _ => throw MissingPluginException(call.method),
        };
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.treeperks.growthrecord/topon'),
      (call) async {
        if (call.method != 'initialize') {
          throw MissingPluginException(call.method);
        }
        return null;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (call) async {
        if (call.method == 'check') return connectivity;
        throw MissingPluginException(call.method);
      },
    );
  });

  testWidgets('Completed onboarding opens Home and keeps the live tabs', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: TPOnboardingManager.completedProgress,
      'tp_dolas_number': 27.5,
    });
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TPApp());
    await tester.pump();
    expect(find.byType(TPHomePage), findsNothing);
    expect(_launchLoading, findsOneWidget);

    await tester.pump(
      TPLaunchController.countdownDuration - const Duration(milliseconds: 1),
    );
    expect(find.byType(TPHomePage), findsNothing);
    await tester.pump(const Duration(milliseconds: 17));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    final balance = find.text(r'$27.50', findRichText: true);
    expect(balance, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tp-tab-tree')));
    await tester.pump();
    expect(find.byType(TPHomePage), findsOneWidget);
    expect(balance, findsOneWidget);
    expect(find.text('Withdraw'), findsOneWidget);

    for (final (tab, page) in [
      ('dice', TPDicePage),
      ('quiz', TPQuizPage),
      ('cash', TPCashPage),
    ]) {
      await tester.tap(find.byKey(ValueKey('tp-tab-$tab')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      expect(find.byKey(ValueKey('tp-page-$tab')), findsOneWidget);
      expect(find.byType(page), findsOneWidget);
      expect(find.byType(TPHomePage), findsNothing);
    }

    await tester.tap(find.byKey(const ValueKey('tp-tab-dice')));
    await tester.pump();
    expect(find.byKey(const ValueKey('tp-dice-home')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tp-tab-tree')));
    await tester.pump();
    expect(find.byType(TPHomePage), findsOneWidget);

    await tester.tap(find.text('Withdraw'));
    await tester.pump();
    expect(find.byType(TPCashPage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tp-tab-quiz')));
    await tester.pump();
    await tester.tap(find.text('Withdraw'));
    await tester.pump();
    expect(find.byType(TPCashPage), findsOneWidget);
    expect(balance, findsOneWidget);
  });

  testWidgets('Back on the main tabs offers exit and Keep Playing opens Quiz', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: TPOnboardingManager.completedProgress,
    });
    var exits = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exits++;
        return null;
      },
    );
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TPApp());
    await tester.pump();
    await tester.pump(
      TPLaunchController.countdownDuration + const Duration(milliseconds: 16),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byType(TPHomePage), findsOneWidget);

    final exitDialog = find.byType(TPExitRetentionDialog);
    Future<void> pressBack() async {
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
    }

    await tester.tap(find.text('Setting', findRichText: true));
    await tester.pump();
    expect(find.byType(TPAccountDialog), findsOneWidget);
    await pressBack();
    expect(find.byType(TPAccountDialog), findsNothing);
    expect(exitDialog, findsNothing);

    for (final tab in TPTab.values) {
      await tester.tap(find.byKey(ValueKey('tp-tab-${tab.name}')));
      await tester.pump();
      await pressBack();
      expect(exitDialog, findsOneWidget);
      await tester.tap(find.text('Keep Playing', findRichText: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(exitDialog, findsNothing);
      expect(find.byType(TPQuizPage), findsOneWidget);
      expect(exits, 0);
    }

    await tester.tap(find.byKey(const ValueKey('tp-tab-cash')));
    await tester.pump();
    await pressBack();
    await pressBack();
    expect(exitDialog, findsNothing);
    expect(find.byType(TPCashPage), findsOneWidget);
    expect(exits, 0);

    await pressBack();
    await tester.tap(find.text('Exit Anyway', findRichText: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(exitDialog, findsNothing);
    expect(exits, 1);
  });

  testWidgets('Reward dialogs use the local balance at two decimals', (
    tester,
  ) async {
    final local = TPLocalProvider.instance;
    SharedPreferences.setMockInitialValues({local.tp_dolas_numberName: 1234});
    final preferences = await SharedPreferences.getInstance();
    local.restoreDollarBalance(preferences);
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final screen in [
      TPRewardDialog(kind: TPRewardDialogKind.moneyAward, onClose: () {}),
      TPRewardDialog(
        kind: TPRewardDialogKind.moneyAwardAlternate,
        onClose: () {},
      ),
      TPDiceDialog(kind: TPDiceDialogKind.fortuneResult, onClose: () {}),
    ]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: screen)));
      expect(find.text(r'$1,234.00', findRichText: true), findsOneWidget);
    }

    await preferences.setDouble(local.tp_dolas_numberName, 56.789);
    local.restoreDollarBalance(preferences);
    await tester.pump();
    expect(find.text(r'$1,234.00', findRichText: true), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(r'$1,234.00', findRichText: true), findsNothing);
    expect(find.text(r'$56.79', findRichText: true), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(r'$56.79', findRichText: true), findsOneWidget);
  });

  testWidgets('Quiz follows live cash, red apple, and golden apple stages', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final local = TPLocalProvider.instance;
    SharedPreferences.setMockInitialValues({local.tp_dolas_numberName: 98.50});
    final preferences = await SharedPreferences.getInstance();
    local.restoreDollarBalance(preferences);
    local.restoreTreeLevel(preferences);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TPQuizPage())),
    );
    await tester.pumpAndSettle();

    final cashPanel = find.byWidgetPredicate(
      (widget) =>
          widget is TPImg &&
          widget.name == 'assets/image/quiz/tp_quiz_question.png',
    );
    final answerB = find.byKey(const ValueKey('tp-quiz-answer-b'));
    final bulletin = find.byKey(const ValueKey('tp-quiz-page-bulletin'));
    final upperLane = find.byKey(const ValueKey('tp-quiz-bulletin-lane-0'));
    final lowerLane = find.byKey(const ValueKey('tp-quiz-bulletin-lane-1'));
    final bulletinBounds = tester.getRect(bulletin);
    final upperLaneBounds = tester.getRect(upperLane);
    final lowerLaneBounds = tester.getRect(lowerLane);
    expect(
      bulletinBounds.top,
      greaterThanOrEqualTo(tester.getRect(answerB).bottom),
    );
    expect(upperLaneBounds.height, closeTo(19, .01));
    expect(lowerLaneBounds.height, closeTo(19, .01));
    expect(lowerLaneBounds.top - upperLaneBounds.bottom, closeTo(11, .01));
    expect(lowerLaneBounds.bottom, closeTo(bulletinBounds.bottom, .01));

    void expectBulletin(String suffix, double minimum, double maximum) {
      final pattern = RegExp(
        r'Player_[a-zA-Z0-9]\*{3}[a-zA-Z0-9]{2} got (\d+) right and earned '
        r'\$?([\d.]+)',
      );
      for (final lane in [upperLane, lowerLane]) {
        final message = find.descendant(
          of: lane,
          matching: find.byType(RichText),
        );
        expect(message, findsOneWidget);
        final copy = tester.widget<RichText>(message).text.toPlainText();
        final match = pattern.firstMatch(copy);
        expect(match, isNotNull);
        expect(int.parse(match!.group(1)!), inInclusiveRange(15, 50));
        expect(
          double.parse(match.group(2)!),
          inInclusiveRange(minimum, maximum),
        );
        expect(copy, endsWith(suffix));
      }
    }

    expect(find.text(r'$98.50', findRichText: true), findsOneWidget);
    expect(cashPanel, findsOneWidget);
    expectBulletin('!', 2, 3);

    expect(await TPHomeProgress.grant(TPHomeStage.cash, 1), .50);
    expect(await TPHomeProgress.grant(TPHomeStage.redApple, 3), 3);
    await tester.pumpAndSettle();
    expect(find.text('Red Apple Tree', findRichText: true), findsOneWidget);
    expect(find.text('3 / 10', findRichText: true), findsOneWidget);
    expectBulletin(' red apples!', 2, 3);
    expect(cashPanel, findsNothing);

    await preferences.setInt(local.tp_pig_levelName, 2);
    await preferences.setDouble(local.tp_pig_level_indexName, 2);
    local.restoreTreeLevel(preferences);
    await tester.pumpAndSettle();
    expect(find.text('Golden Apple Tree', findRichText: true), findsOneWidget);
    expect(find.text('2 / 5', findRichText: true), findsOneWidget);
    expectBulletin(' golden apples!', 0.2, 0.5);
    expect(cashPanel, findsNothing);
  });

  testWidgets('Both Quiz bulletin lanes scroll right without a blank frame', (
    tester,
  ) async {
    final config = await TPGameProgress.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 310,
              height: TPQuizPageBulletin.height,
              child: TPQuizPageBulletin(
                config: config,
                stage: TPHomeStage.cash,
                dollarBalance: 22.86,
                applesCollected: 0,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final lanes = [
      for (var index = 0; index < 2; index++)
        find.byKey(ValueKey('tp-quiz-bulletin-lane-$index')),
    ];
    final viewports = lanes.map(tester.getRect).toList();
    final flights = find.byWidgetPredicate((widget) {
      final key = widget.key;
      return widget is Transform &&
          key is ValueKey<String> &&
          key.value.startsWith('tp-quiz-bulletin-flight-');
    });

    Map<Key, ({Rect bounds, String message})> positions(Finder lane) {
      final result = <Key, ({Rect bounds, String message})>{};
      final laneFlights = find.descendant(of: lane, matching: flights);
      for (final flight in tester.widgetList<Transform>(laneFlights)) {
        final text = find.descendant(
          of: find.byWidget(flight),
          matching: find.byType(RichText),
        );
        result[flight.key!] = (
          bounds: tester.getRect(find.byWidget(flight.child!)),
          message: tester.widget<RichText>(text).text.toPlainText(),
        );
      }
      return result;
    }

    final previous = lanes.map(positions).toList();
    expect(
      previous[0].values.first.bounds.left,
      isNot(closeTo(previous[1].values.first.bounds.left, .01)),
    );
    final seen = List.generate(lanes.length, (_) => <Key>{});
    final handoffs = List.generate(lanes.length, (_) => <(Key, Key)>{});
    for (
      var frame = 0;
      frame < 192 && handoffs.any((pairs) => pairs.length < 2);
      frame++
    ) {
      await tester.pump(const Duration(milliseconds: 125));
      for (final (index, lane) in lanes.indexed) {
        final viewport = viewports[index];
        final current = positions(lane);
        final visible =
            current.entries
                .where((entry) => entry.value.bounds.overlaps(viewport))
                .toList()
              ..sort(
                (a, b) => a.value.bounds.left.compareTo(b.value.bounds.left),
              );
        expect(visible, isNotEmpty);
        for (final entry in visible) {
          if (seen[index].add(entry.key)) {
            expect(
              entry.value.message,
              matches(r'Player_[A-Za-z0-9]\*{3}[A-Za-z0-9]{2}'),
            );
          }
          if (previous[index][entry.key] case final old?) {
            expect(entry.value.message, old.message);
            expect(entry.value.bounds.width, closeTo(old.bounds.width, .01));
            if (old.bounds.overlaps(viewport)) {
              final displacement = entry.value.bounds.left - old.bounds.left;
              expect(displacement, greaterThan(0));
              expect(displacement, lessThan(viewport.width * .15));
            }
          }
        }
        for (final entry in previous[index].entries) {
          if (!current.containsKey(entry.key) &&
              entry.value.bounds.overlaps(viewport)) {
            expect(
              entry.value.bounds.left,
              greaterThan(viewport.right - viewport.width * .15),
            );
          }
        }
        if (visible.length >= 2 &&
            visible.first.value.bounds.left < viewport.left &&
            visible.last.value.bounds.right > viewport.right) {
          expect(
            visible.last.value.bounds.left - visible.first.value.bounds.right,
            closeTo(80, .01),
          );
          handoffs[index].add((visible.first.key, visible.last.key));
        }
        previous[index] = current;
      }
    }
    for (final (index, pairs) in handoffs.indexed) {
      expect(pairs, hasLength(greaterThanOrEqualTo(2)));
      expect(seen[index], hasLength(greaterThanOrEqualTo(3)));
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Both payment methods offer 100 and 150 dollar withdrawals', (
    tester,
  ) async {
    final local = TPLocalProvider.instance;
    SharedPreferences.setMockInitialValues({
      local.tp_dolas_numberName: 80.0,
      local.tp_account_seled_indexName: 1,
    });
    final preferences = await SharedPreferences.getInstance();
    local.restoreDollarBalance(preferences);
    local.restorePaymentSelection(preferences);
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TPCashPage())),
    );

    Finder card(int method, int option) =>
        find.byKey(ValueKey('tp-cash-method-$method-$option'));
    const cardOptions = [(0, 0), (0, 1), (1, 0), (1, 1)];

    void expectSelection(int selectedMethod, int selectedOption) {
      for (final (method, option) in cardOptions) {
        final selection = find.descendant(
          of: card(method, option),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.selected != null,
          ),
        );
        expect(
          tester.widget<Semantics>(selection).properties.selected,
          (method, option) == (selectedMethod, selectedOption),
          reason: 'Selection for withdrawal card $method-$option',
        );
      }
      expect(
        preferences.getInt(local.tp_account_seled_indexName),
        selectedMethod,
      );
      expect(
        find.text(
          selectedOption == 0
              ? r'$20.00 More Needed To Withdraw $100'
              : r'$70.00 More Needed To Withdraw $150',
          findRichText: true,
        ),
        findsOneWidget,
      );
    }

    for (var method = 0; method < 2; method++) {
      expect(
        find.descendant(of: card(method, 0), matching: find.text(r'$100')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card(method, 1), matching: find.text(r'$150')),
        findsOneWidget,
      );
    }
    expectSelection(1, 0);
    for (final (method, option) in [(0, 1), (1, 1), (1, 0), (0, 0)]) {
      await tester.tap(card(method, option));
      await tester.pump();
      expectSelection(method, option);
    }
  });

  testWidgets(
    'The displayed player ID is shared and survives a new app session',
    (tester) async {
      final ids = await Future.wait([
        TPInstallPlayerId.load(),
        TPInstallPlayerId.load(),
      ]);
      expect(ids.first, matches(RegExp(r'^[1-9]\d{15}$')));
      expect(ids.last, ids.first);
      final label = find.text('ID: ${ids.first}');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TPOnboardingSteps01To05(step: 2, onNext: () {})),
        ),
      );
      await tester.pump();
      expect(label, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      SharedPreferences.resetStatic();
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TPCashPage())),
      );
      await tester.pump();
      expect(label, findsOneWidget);
    },
  );

  testWidgets('The Settings button opens the shared dialog from each tab', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: TPOnboardingManager.completedProgress,
    });
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: TPOnboardingFlow(repeatAfterCompletion: false)),
    );
    await tester.pump();

    final settings = find.byType(TPHomeSettings);
    final dialog = find.byType(TPAccountDialog);
    for (final tab in [TPTab.tree, TPTab.quiz, TPTab.cash]) {
      await tester.tap(find.byKey(ValueKey('tp-tab-${tab.name}')));
      await tester.pump();
      expect(settings.hitTestable(), findsOneWidget);
      await tester.tap(settings);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        tester.widget<TPAccountDialog>(dialog).kind,
        TPAccountDialogKind.settings,
      );
      expect(find.text('Sound Effects'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(dialog, findsNothing);
      expect(find.byKey(ValueKey('tp-page-${tab.name}')), findsOneWidget);
    }
  });

  testWidgets('Each Quiz 06 state shows its own answer panel below the tip', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const states = [
      TPQuizDialogKind.withdrawalAccess,
      TPQuizDialogKind.appleStage,
      TPQuizDialogKind.goldenAppleStage,
    ];
    final panel = find.byKey(const ValueKey('tp-quiz-dialog-answer-panel'));
    final tip = find.byKey(const ValueKey('tp-quiz-dialog-tip'));
    for (final kind in states) {
      await tester.pumpWidget(
        MaterialApp(
          home: TPQuizDialog(kind: kind, onClose: () {}),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(TPQuizPage), findsNothing);
      expect(panel, findsOneWidget);
      expect(
        tester.getTopLeft(panel).dy,
        greaterThan(tester.getBottomRight(tip).dy),
      );
      expect(tester.getBottomRight(panel).dy, lessThan(568));
      expect(
        find.descendant(
          of: panel,
          matching: find.text('When can you withdraw\nyou cash?'),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('A, Jupiter, Correct'), findsOneWidget);
      expect(find.bySemanticsLabel('B, Mars, Incorrect'), findsOneWidget);
    }
  });

  testWidgets(
    'Quiz pays after the ad for a wrong answer and loops the encrypted bank',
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
      const firstQuestion = 'How many months are in a year?';
      final answerA = find.byKey(const ValueKey('tp-quiz-answer-a'));
      final answerB = find.byKey(const ValueKey('tp-quiz-answer-b'));
      final badgeA = find.byKey(const ValueKey('tp-quiz-answer-badge-a'));
      final badgeB = find.byKey(const ValueKey('tp-quiz-answer-badge-b'));
      final question = find.byKey(const ValueKey('tp-quiz-question'));
      final hint = find.byKey(const ValueKey('tp-quiz-answer-hint'));
      final claim = find.byKey(const ValueKey('tp-quiz-dialog-claim'));
      final reward = find.byType(TPQuizDialog);
      final payout = find.byType(TPEarningsAnimation);
      final ads = TPPigAds();
      if (!ads.skipAd) {
        expect((await CloudX.initialize(appKey: 'test')).success, isTrue);
        ads.preloadForLaunch('cloudx', interstitial: false);
        await _sendRewardEvent(tester, 'Loaded');
      }

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TPQuizPage())),
      );
      await tester.pumpAndSettle();

      expect(find.text(firstQuestion), findsOneWidget);
      expect(find.byType(TPQuizAnswerResult), findsNothing);
      await tester.tap(answerA);
      await tester.pumpAndSettle();
      final wrongResult = tester.widget<TPQuizAnswerResult>(
        find.byType(TPQuizAnswerResult),
      );
      expect(wrongResult.answer, '10');
      expect(wrongResult.correct, isFalse);
      final correctButton = find.descendant(
        of: answerB,
        matching: find.byType(InkWell),
      );
      expect(tester.widget<InkWell>(correctButton).onTap, isNull);
      expect(tester.getSize(badgeA), const Size(34, 34));
      expect(badgeB, findsNothing);
      expect(hint, findsNothing);
      expect(claim, findsOneWidget);
      expect(
        find.descendant(of: reward, matching: find.byType(TPAdBadge)),
        findsOneWidget,
      );
      final offer = tester.widget<TPQuizDialog>(reward).rewardAmount;
      expect(offer, inInclusiveRange(8, 12));
      expect(TPDiceProgress.instance.quizCorrectAnswers, 0);
      expect(preferences.getDouble(local.tp_dolas_numberName), 20);
      expect(payout, findsNothing);

      await tester.tap(claim);
      await tester.pump();
      await tester.pump();
      if (!ads.skipAd) {
        expect(rewardAdShows, 1);
        expect(reward, findsOneWidget);
        expect(payout, findsNothing);
        expect(preferences.getDouble(local.tp_dolas_numberName), 20);
        await _sendRewardEvent(tester, 'Hidden');
        await tester.pump();
      }
      expect(
        tester.widget<TPEarningsAnimation>(payout).rewardLabel,
        TPPaymentConfig.money(offer),
      );
      expect(
        preferences.getDouble(local.tp_dolas_numberName),
        closeTo(20 + offer, .001),
      );
      expect(rewardAdShows, ads.skipAd ? 0 : 1);
      expect(find.text(firstQuestion), findsOneWidget);
      await tester.pumpAndSettle();
      expect(payout, findsNothing);
      expect(find.text(bank[1].prompt), findsOneWidget);
      expect(find.byType(TPQuizAnswerResult), findsNothing);
      expect(hint, findsNothing);

      final prompts = {firstQuestion};
      for (final item in bank.skip(1)) {
        expect(tester.widget<TPText>(question).text, item.prompt);
        expect(prompts.add(item.prompt), isTrue);
        await tester.tap(item.correctIndex == 0 ? answerA : answerB);
        await tester.pumpAndSettle();
        expect(claim, findsOneWidget);
        expect(tester.widget<TPText>(question).text, item.prompt);
        expect(hint, findsNothing);
        final result = tester.widget<TPQuizAnswerResult>(
          find.byType(TPQuizAnswerResult),
        );
        expect(result.correct, isTrue);
        expect(result.answer, item.options[item.correctIndex]);
        expect(
          (item.correctIndex == 0 ? answerB : answerA).hitTestable(),
          findsNothing,
        );
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
        expect(claim, findsNothing);
        expect(find.byType(TPQuizAnswerResult), findsNothing);
      }
      expect(prompts, hasLength(50));
      expect(find.text(firstQuestion), findsOneWidget);
    },
  );

  testWidgets(
    'Quiz points to the answer after three idle seconds on each new question',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final hint = find.byKey(const ValueKey('tp-quiz-answer-hint'));
      final answerB = find.byKey(const ValueKey('tp-quiz-answer-b'));
      final answerA = find.byKey(const ValueKey('tp-quiz-answer-a'));
      final question = find.byKey(const ValueKey('tp-quiz-question'));
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TPQuizPage())),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2999));
      expect(hint, findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(hint, findsOneWidget);
      expect(
        tester.getTopLeft(hint).dy,
        greaterThan(tester.getTopLeft(answerB).dy),
      );

      await tester.tap(answerB);
      await tester.pumpAndSettle();
      expect(hint, findsNothing);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.text('Which planet do we live on?'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(hint, findsNothing);
      await tester.tap(question);
      await tester.pump(const Duration(milliseconds: 2999));
      expect(hint, findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(hint, findsOneWidget);
      expect(
        tester.getTopLeft(hint).dy,
        lessThan(tester.getTopLeft(answerB).dy),
      );
      expect(
        tester.getTopLeft(hint).dy,
        greaterThan(tester.getTopLeft(answerA).dy),
      );
    },
  );

  testWidgets(
    'Launch loads immediately and resumes the saved onboarding step',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final start = find.text('Start');
      final consent = find.byKey(const ValueKey('tp_launch_consent'));

      await tester.pumpWidget(const TPApp());
      expect(start, findsNothing);
      expect(consent, findsNothing);
      expect(_launchLoading, findsOneWidget);
      await tester.pump();
      expect(start, findsNothing);
      expect(consent, findsNothing);
      expect(_launchLoading, findsOneWidget);
      final indicator = find.byType(LinearProgressIndicator);
      expect(tester.widget<LinearProgressIndicator>(indicator).value, 0);

      const halfway = Duration(seconds: 5);
      await tester.pump(halfway);
      expect(
        tester.widget<LinearProgressIndicator>(indicator).value,
        closeTo(.5, .01),
      );
      await tester.pump(
        TPLaunchController.countdownDuration -
            halfway -
            const Duration(milliseconds: 1),
      );
      expect(_launchLoading, findsOneWidget);
      expect(find.byKey(const ValueKey('tp-onboarding-overlay')), findsNothing);
      await tester.pump(const Duration(milliseconds: 17));
      await tester.pump(const Duration(milliseconds: 350));
      await _showOnboardingStep(tester, 1);
      await tester.tap(find.byKey(const ValueKey('tp-onboarding-next-1')));
      await _showOnboardingStep(tester, 2);

      await tester.pumpWidget(const SizedBox.shrink());
      SharedPreferences.resetStatic();
      await tester.pumpWidget(const TPApp());
      expect(start, findsNothing);
      expect(consent, findsNothing);
      expect(_launchLoading, findsOneWidget);
      await tester.pump();
      await tester.pump(
        TPLaunchController.countdownDuration + const Duration(milliseconds: 16),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await _showOnboardingStep(tester, 2);
    },
  );

  testWidgets('The first ad can be skipped after two failed attempts', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: TPOnboardingManager.firstAdStep,
    });
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TPApp());
    await tester.pump();
    await tester.pump(
      TPLaunchController.countdownDuration + const Duration(milliseconds: 16),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await _showOnboardingStep(tester, TPOnboardingManager.firstAdStep);

    final bonus = find.byKey(const ValueKey('tp-onboarding-next-6'));
    final skip = find.byKey(const ValueKey('tp-onboarding-skip-ad'));
    expect(skip, findsNothing);
    for (var attempt = 1; attempt <= 2; attempt++) {
      await _sendRewardEvent(tester, 'Loaded');
      await tester.tap(bonus.hitTestable());
      await tester.pump();
      expect(rewardAdShows, attempt);
      await _sendRewardEvent(tester, 'DisplayFailed');
      await _sendRewardEvent(tester, 'Hidden');
      expect(skip, attempt == 1 ? findsNothing : findsOneWidget);
      if (attempt == 1) {
        expect(find.text('Ad unavailable. Try again.'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 250));
      }
    }
    await tester.tap(skip.hitTestable());
    await _showOnboardingStep(tester, TPOnboardingManager.firstAdStep + 1);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getDouble('tp_dolas_number'), isNull);
  });

  testWidgets(
    'Onboarding plays two live quiz questions and continues to Quiz',
    (tester) async {
      Future<void> dismissWithdrawalGuide() async {
        await tester.pump();
        if (find.byType(TPEventDialog).evaluate().isEmpty) return;
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
      }

      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const TPApp());
      await tester.pump();
      await tester.pump(
        TPLaunchController.countdownDuration + const Duration(milliseconds: 16),
      );
      await tester.pump(const Duration(milliseconds: 350));

      final skipAd = TPPigAds().skipAd;
      State<TPMainTabPage>? liveTabs;
      for (var step = 1; step < TPOnboardingManager.advertiserStep; step++) {
        if (step == TPOnboardingManager.quizSettlementStep) continue;
        await _showOnboardingStep(tester, step);
        expect(find.text('Skip', findRichText: true), findsNothing);
        if (step == 4) {
          await tester.pump(const Duration(milliseconds: 580));
          expect(find.text(r'$100', findRichText: true), findsOneWidget);
        }
        if (step == 5) {
          expect(find.byType(TPHomePage), findsOneWidget);
          expect(
            tester
                .widget<TPMainTabPage>(find.byType(TPMainTabPage))
                .enableExitRetention,
            isFalse,
          );
          liveTabs = tester.state<State<TPMainTabPage>>(
            find.byType(TPMainTabPage),
          );
        }
        if (step == 6) {
          final firstBonus = find.byKey(const ValueKey('tp-onboarding-next-6'));
          if (!skipAd) {
            await _sendRewardEvent(tester, 'Loaded');
            await tester.tap(firstBonus);
            await tester.pump();
            expect(rewardAdShows, 1);
            await _sendRewardEvent(tester, 'DisplayFailed');
            await _sendRewardEvent(tester, 'Hidden');
            expect(firstBonus, findsOneWidget);
            expect(
              (await SharedPreferences.getInstance()).getDouble(
                'tp_dolas_number',
              ),
              isNull,
            );
            await _sendRewardEvent(tester, 'Loaded');
          }

          await tester.tap(firstBonus);
          await tester.pump();
          expect(rewardAdShows, skipAd ? 0 : 2);
          if (!skipAd) {
            await _sendRewardEvent(tester, 'Displayed');
            await _sendRewardEvent(tester, 'Hidden');
            await _sendRewardEvent(tester, 'Hidden');
          }
          expect(
            (await SharedPreferences.getInstance()).getDouble(
              'tp_dolas_number',
            ),
            22.86,
          );
          continue;
        }
        if (step == 7) {
          await tester.tapAt(const Offset(187, 563));
          await tester.pump();
          continue;
        }
        if (step == 9) {
          expect(find.byType(TPQuizPage), findsOneWidget);
          await _answerGuideQuestions(tester, chooseOtherAnswer: true);
          expect(rewardAdShows, skipAd ? 0 : 2);
          final current = (await SharedPreferences.getInstance()).getDouble(
            'tp_dolas_number',
          );
          expect(current, inInclusiveRange(38.86, 46.86));
          expect(find.byType(TPEventDialog), findsNothing);
          continue;
        }
        if (step == 11) {
          await tester.pump(const Duration(seconds: 4));
          continue;
        }
        final next = find.byKey(ValueKey('tp-onboarding-next-$step'));
        expect(next.hitTestable(), findsOneWidget);
        await tester.tap(next);
      }
      final preferences = await SharedPreferences.getInstance();
      await _showOnboardingStep(tester, TPOnboardingManager.advertiserStep);
      expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
      expect(find.byType(TPDiceDialog), findsNothing);
      expect(find.byType(TPEventDialog), findsNothing);
      await tester.tapAt(const Offset(28, 700));
      await _showOnboardingStep(tester, TPOnboardingManager.lastStep);
      expect(find.byKey(const ValueKey('tp-page-dice')), findsOneWidget);
      expect(find.text('Official Notice'), findsOneWidget);
      const notice = ValueKey('tp-onboarding-step-13');
      expect(
        find.descendant(
          of: find.byKey(notice),
          matching: find.text(
            TPPaymentConfig.money(preferences.getDouble('tp_dolas_number')!),
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(notice),
          matching: find.textContaining(
            RegExp(
              r'Pass (?:[34],\d{3}|5,000) users and get \$100 instantly\.',
            ),
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
      expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
      expect(find.byType(TPDiceDialog), findsNothing);
      expect(find.byType(TPEventDialog), findsNothing);

      final earnNow = find.byKey(const ValueKey('tp-onboarding-next-13'));
      expect(
        find.descendant(
          of: earnNow,
          matching: find.text('Earn Now', findRichText: true),
        ),
        findsOneWidget,
      );
      await tester.tap(earnNow);
      await tester.pump();
      await dismissWithdrawalGuide();
      expect(find.byKey(const ValueKey('tp-onboarding-overlay')), findsNothing);
      expect(
        preferences.getInt(TPOnboardingManager.progressKey),
        TPOnboardingManager.completedProgress,
      );
      expect(find.byKey(const ValueKey('tp-page-quiz')), findsOneWidget);
      expect(
        tester.widget<TPQuizPage>(find.byType(TPQuizPage)).isOnboarding,
        isFalse,
      );
      final questions = await _loadQuizQuestions(tester);
      expect(
        find.text(questions[TPOnboardingManager.quizQuestionCount].prompt),
        findsOneWidget,
      );
      expect(find.byType(TPDiceDialog), findsNothing);
      expect(TPDailyCheckIn.hasStarted(preferences), isFalse);
      expect(tester.state(find.byType(TPMainTabPage)), same(liveTabs));

      await tester.tap(find.byKey(const ValueKey('tp-tab-tree')));
      await _claimFirstCheckIn(tester);
      expect(find.byKey(const ValueKey('tp-page-tree')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      SharedPreferences.resetStatic();
      await tester.pumpWidget(const TPApp());
      await tester.pump();
      await tester.pump(
        TPLaunchController.countdownDuration + const Duration(milliseconds: 16),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.byType(TPHomePage), findsOneWidget);
      expect(find.byKey(const ValueKey('tp-onboarding-overlay')), findsNothing);
      expect(find.byType(TPDiceDialog), findsNothing);
    },
  );

  testWidgets(
    'The small-screen introduction fills the display and saves progress',
    (tester) async {
      const size = Size(320, 568);
      await tester.binding.setSurfaceSize(size);
      tester.view.devicePixelRatio = 1;
      const insets = FakeViewPadding(top: 24, bottom: 28);
      tester.view.padding = insets;
      tester.view.viewPadding = insets;
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
        tester.view.reset();
      });
      await tester.pumpWidget(const MaterialApp(home: TPOnboardingFlow()));
      await _showOnboardingStep(tester, 1);
      expect(
        tester.getRect(
          find.byKey(const ValueKey('tp-onboarding-intro-backdrop')),
        ),
        Offset.zero & size,
      );
      await tester.tap(find.byKey(const ValueKey('tp-onboarding-next-1')));
      await _showOnboardingStep(tester, 2);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getInt(TPOnboardingManager.progressKey), 2);
    },
  );

  testWidgets('The small-screen guide scrolls and taps the live Quiz page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: 9,
    });
    final preferences = await SharedPreferences.getInstance();
    TPLocalProvider.instance.restoreDollarBalance(preferences);
    TPLocalProvider.instance.restoreTreeLevel(preferences);
    await tester.binding.setSurfaceSize(const Size(320, 568));
    tester.view.devicePixelRatio = 1;
    const insets = FakeViewPadding(top: 24, bottom: 28);
    tester.view.padding = insets;
    tester.view.viewPadding = insets;
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
      tester.view.reset();
    });
    await tester.pumpWidget(const MaterialApp(home: TPOnboardingFlow()));
    await _showOnboardingStep(tester, 9);

    await tester.dragFrom(const Offset(160, 360), const Offset(0, -170));
    await tester.pump(const Duration(milliseconds: 350));
    await _answerGuideQuestions(tester);
    await _showOnboardingStep(
      tester,
      TPOnboardingManager.quizSettlementStep + 1,
    );
    expect(find.byType(TPHomePage), findsOneWidget);
  });

  testWidgets(
    'Guided Quiz keeps each reward exactly once when restarted during payout',
    (tester) async {
      const quizStep = TPOnboardingManager.quizStep;
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: quizStep,
      });
      final initialPreferences = await SharedPreferences.getInstance();
      TPLocalProvider.instance.restoreDollarBalance(initialPreferences);
      TPLocalProvider.instance.restoreTreeLevel(initialPreferences);
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: TPOnboardingFlow()));
      await _showOnboardingStep(tester, quizStep);

      final questions = await _loadQuizQuestions(tester);
      var expectedBalance = 0.0;
      for (
        var index = 0;
        index < TPOnboardingManager.quizQuestionCount;
        index++
      ) {
        final preferences = await SharedPreferences.getInstance();
        final question = questions[index];
        _expectGuidedQuizProgress(tester, index);
        expect(find.text(question.prompt), findsOneWidget);
        final incorrect = question.correctIndex == 0 ? 'b' : 'a';
        await tester.tap(
          find.byKey(ValueKey('tp-quiz-answer-$incorrect')).hitTestable(),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
        final offer = tester.widget<TPQuizDialog>(find.byType(TPQuizDialog));
        expect(offer.rewardAmount, inInclusiveRange(8, 12));
        expect(
          preferences.getDouble('tp_dolas_number') ?? 0,
          closeTo(expectedBalance, .001),
        );
        await tester.tap(
          find.byKey(const ValueKey('tp-quiz-dialog-claim')).hitTestable(),
        );
        await tester.pump();
        await tester.pump();
        _expectGuidedQuizProgress(tester, index);
        expect(find.byType(TPEarningsAnimation), findsOneWidget);
        expectedBalance += offer.rewardAmount;
        expect(
          preferences.getDouble('tp_dolas_number'),
          closeTo(expectedBalance, .001),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        SharedPreferences.resetStatic();
        await tester.pumpWidget(const MaterialApp(home: TPOnboardingFlow()));
        final nextStep = index + 1 == TPOnboardingManager.quizQuestionCount
            ? TPOnboardingManager.quizSettlementStep + 1
            : quizStep;
        await _showOnboardingStep(tester, nextStep);

        final restored = TPDiceProgress();
        await restored.load();
        expect(
          (await SharedPreferences.getInstance()).getDouble('tp_dolas_number'),
          closeTo(expectedBalance, .001),
        );
        expect(restored.quizCorrectAnswers, index + 1);
        expect(restored.throwsLeft, TPDiceProgress.initialThrows);
        restored.dispose();
      }
    },
  );

  testWidgets('Step 07 bills rise from the cash artwork and fade in order', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: 7,
    });
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TPOnboardingFlow()));
    await tester.pump();

    final step = find.byKey(const ValueKey('tp-onboarding-step-7'));
    final flight = find.byKey(const ValueKey('tp-onboarding-reward-flight-7'));
    final cashArtwork = find.descendant(
      of: step,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is TPImg && widget.name.endsWith('/tp_home_cash.png'),
      ),
    );
    final firstBill = find.byKey(const ValueKey('tp-onboarding-reward-bill-0'));
    final secondBill = find.byKey(
      const ValueKey('tp-onboarding-reward-bill-1'),
    );

    await tester.pump(const Duration(milliseconds: 16));
    final start = tester.getCenter(firstBill);
    expect((start - tester.getCenter(cashArtwork)).distance, lessThan(2));
    await tester.pump(const Duration(milliseconds: 284));
    expect(tester.getCenter(firstBill).dy, lessThan(start.dy - 50));

    await tester.pump(const Duration(milliseconds: 570));
    expect(
      tester.getCenter(firstBill).dy,
      closeTo(tester.getTopLeft(flight).dy + 145, .1),
    );
    await tester.pump(const Duration(milliseconds: 75));
    expect(firstBill, findsNothing);
    expect(secondBill, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 554));
    expect(step, findsOneWidget);
    expect(find.byKey(const ValueKey('tp-onboarding-step-8')), findsNothing);
    await tester.pump(const Duration(milliseconds: 3501));
    await _showOnboardingStep(tester, 8);
  });

  testWidgets('Step 08 callouts slide in from the actual display edges', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: 8,
    });
    const size = Size(320, 568);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TPOnboardingFlow()));
    await tester.pump();
    final left = find.byKey(const ValueKey('tp-onboarding-callout-left-8'));
    final right = find.byKey(const ValueKey('tp-onboarding-callout-right-8'));

    expect(
      find.textContaining(
        RegExp(r'^(24:00:00|23:[0-5]\d:[0-5]\d)$'),
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(tester.getRect(left).right, lessThanOrEqualTo(.1));
    expect(tester.getRect(right).left, greaterThanOrEqualTo(size.width - .1));
    await tester.pump(const Duration(milliseconds: 610));
    expect(tester.getRect(left).left, lessThan(0));
    expect(tester.getRect(left).right, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 360));
    expect(tester.getRect(left).left, closeTo(0, .1));
    expect(tester.getRect(right).left, closeTo(size.width, .1));
    await tester.pump(const Duration(milliseconds: 730));
    expect(tester.getRect(right).right, closeTo(size.width, .1));
  });

  for (final automatic in [true, false]) {
    testWidgets(
      automatic
          ? 'Step 12 opens Official Notice automatically after two seconds'
          : 'Step 12 opens Official Notice on a tap outside the banner',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          TPOnboardingManager.progressKey: TPOnboardingManager.advertiserStep,
        });
        await tester.binding.setSurfaceSize(const Size(375, 812));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        _disableAnimations(tester);
        await tester.pumpWidget(
          const MaterialApp(
            home: TPOnboardingFlow(repeatAfterCompletion: false),
          ),
        );
        await tester.pump();

        final preferences = await SharedPreferences.getInstance();
        final step = find.byKey(const ValueKey('tp-onboarding-step-12'));
        final notice = find.byKey(const ValueKey('tp-onboarding-step-13'));
        expect(step, findsOneWidget);
        expect(notice, findsNothing);
        expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
        expect(find.byType(TPDiceDialog), findsNothing);
        if (automatic) {
          await tester.pump(const Duration(milliseconds: 1999));
          expect(step, findsOneWidget);
          expect(notice, findsNothing);
          expect(find.byType(TPDiceDialog), findsNothing);
          await tester.pump(const Duration(milliseconds: 1));
        } else {
          await tester.tapAt(const Offset(28, 700));
        }
        await tester.pump();
        expect(step, findsNothing);
        expect(notice, findsOneWidget);
        expect(find.byKey(const ValueKey('tp-page-dice')), findsOneWidget);
        expect(
          preferences.getInt(TPOnboardingManager.progressKey),
          TPOnboardingManager.lastStep,
        );
        await tester.pump(const Duration(seconds: 2));
        expect(notice, findsOneWidget);
        expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
        expect(find.byType(TPDiceDialog), findsNothing);
        expect(find.byType(TPEventDialog), findsNothing);

        await tester.tap(find.byKey(const ValueKey('tp-onboarding-next-13')));
        await tester.pump();
        expect(notice, findsNothing);
        expect(TPOnboardingManager.hasCompleted(preferences), isTrue);
        expect(find.byKey(const ValueKey('tp-page-quiz')), findsOneWidget);
        expect(find.byType(TPDiceDialog), findsNothing);
      },
    );
  }

  testWidgets('Step 05 shows the coach and scrolls both bulletins', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: 5,
    });
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TPOnboardingFlow()));
    await _showOnboardingStep(tester, 5);

    expect(
      find.textContaining(
        r'I earned $200 from Advertisers',
        findRichText: true,
      ),
      findsOneWidget,
    );

    Finder tickerText(int lane) => find
        .descendant(
          of: find.byKey(ValueKey('tp-onboarding-bulletin-$lane')),
          matching: find.byType(RichText),
        )
        .first;

    double tickerX(int lane) => tester.getTopLeft(tickerText(lane)).dx;

    void checkCopy(int lane) {
      final text = tester.widget<RichText>(tickerText(lane)).text.toPlainText();
      expect(text, matches(RegExp(r'Player_[a-zA-Z0-9]{2}\*{3}[a-zA-Z0-9]')));
      final amount = RegExp(r'\$(\d+)!?$').firstMatch(text)?.group(1);
      expect(int.tryParse(amount ?? ''), inInclusiveRange(30, 100));
    }

    checkCopy(1);
    checkCopy(2);
    final first = tickerX(1);
    final second = tickerX(2);
    await tester.pump(const Duration(milliseconds: 250));
    expect(tickerX(1), lessThan(first));
    expect(tickerX(2), lessThan(second));

    await tester.pump(const Duration(seconds: 5));
    await _showOnboardingStep(tester, 6);
  });

  testWidgets('Comparison shows fixed example amounts and staggers the cards', (
    tester,
  ) async {
    final local = TPLocalProvider.instance;
    const actualBalance = 56.78;
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: 2,
      local.tp_dolas_numberName: actualBalance,
    });
    final preferences = await SharedPreferences.getInstance();
    local.restoreDollarBalance(preferences);
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TPOnboardingFlow()));
    await tester.pump();

    double opacity(String side) => tester
        .widget<Opacity>(find.byKey(ValueKey('tp-onboarding-comparison-$side')))
        .opacity;

    expect(opacity('left'), 0);
    expect(opacity('right'), 0);
    await tester.pump(const Duration(milliseconds: 700));
    expect(opacity('left'), inExclusiveRange(0, 1));
    expect(opacity('right'), 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(opacity('left'), 1);
    expect(opacity('right'), 0);
    await tester.pump(const Duration(milliseconds: 450));
    expect(opacity('right'), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(opacity('right'), 1);

    final amount = find.text(r'$100', findRichText: true);
    expect(amount, findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tp-onboarding-comparison-right')),
        matching: amount,
      ),
      findsOneWidget,
    );
    expect(find.text(r'$*****', findRichText: true), findsOneWidget);
    expect(find.text(r'$56.78', findRichText: true), findsNothing);
    expect(local.tp_dolas_number, actualBalance);
    expect(preferences.getDouble(local.tp_dolas_numberName), actualBalance);
  });

  testWidgets('Logo rows scroll together and dialogues enter independently', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TPOnboardingFlow()));
    await tester.pump();

    double dialogueOpacity(int index) => tester
        .widget<Opacity>(find.byKey(ValueKey('tp-onboarding-dialogue-$index')))
        .opacity;

    for (var row = 1; row <= 3; row++) {
      final logoRow = find.byKey(ValueKey('tp-onboarding-brand-row-$row'));
      expect(logoRow, findsOneWidget);
      expect(
        find.ancestor(of: logoRow, matching: find.byType(Opacity)),
        findsNothing,
      );
    }
    expect(dialogueOpacity(1), 0);
    expect(dialogueOpacity(2), 0);
    await tester.pump(const Duration(milliseconds: 360));
    expect(dialogueOpacity(1), inExclusiveRange(0, 1));
    expect(dialogueOpacity(2), 0);
    await tester.pump(const Duration(milliseconds: 390));
    expect(dialogueOpacity(1), 1);
    expect(dialogueOpacity(2), 0);
    await tester.pump(const Duration(milliseconds: 340));
    expect(dialogueOpacity(2), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 1310));
    expect(dialogueOpacity(2), 1);

    List<double> rowOffsets() => [
      for (var row = 1; row <= 3; row++)
        tester
            .getTopLeft(
              find
                  .descendant(
                    of: find.byKey(ValueKey('tp-onboarding-brand-row-$row')),
                    matching: find.byType(TPImg),
                  )
                  .first,
            )
            .dx,
    ];

    final first = rowOffsets();
    await tester.pump(const Duration(milliseconds: 250));
    final second = rowOffsets();
    expect(second[0], lessThan(first[0]));
    expect(second[1], greaterThan(first[1]));
    expect(second[2], lessThan(first[2]));

    await tester.pump(const Duration(seconds: 30));
    final later = rowOffsets();
    await tester.pump(const Duration(milliseconds: 250));
    final stillMoving = rowOffsets();
    for (var row = 0; row < later.length; row++) {
      expect(stillMoving[row], isNot(closeTo(later[row], 0.1)));
    }
  });

  testWidgets('Home cash bubbles work after migrating the old final step', (
    tester,
  ) async {
    const initialBalance = 87.57;
    final balanceKey = TPLocalProvider.instance.tp_dolas_numberName;
    const deadlineKey = TPHomeProgress.timedBubbleReadyKey;
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: 16,
      balanceKey: initialBalance,
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const TPApp());
    await tester.pump();
    await tester.pump(
      TPLaunchController.countdownDuration + const Duration(milliseconds: 16),
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('tp-page-tree')), findsOneWidget);
    expect(find.byKey(const ValueKey('tp-onboarding-overlay')), findsNothing);
    await _claimFirstCheckIn(tester);
    await tester.pump(const Duration(seconds: 3));
    Finder bubble(int order) => find.byKey(ValueKey('tp-home-bubble-$order'));
    Finder action(int order) =>
        find.descendant(of: bubble(order), matching: find.byType(InkWell));
    final deadline = DateTime.fromMillisecondsSinceEpoch(
      preferences.getInt(deadlineKey)!,
    );
    expect(
      deadline.difference(DateTime.now()).inSeconds,
      inInclusiveRange(1795, 1800),
    );
    expect(action(4), findsNothing);

    final skipAd = TPPigAds().skipAd;
    var expectedBalance = initialBalance;
    for (final (index, order) in [2, 5].indexed) {
      final amount = find.descendant(
        of: bubble(order),
        matching: find.byWidgetPredicate(
          (widget) => widget is TPText && widget.text.startsWith(r'$'),
        ),
      );
      final offer = tester.widget<TPText>(amount).text;
      if (!skipAd) await _sendRewardEvent(tester, 'Loaded');
      await tester.tap(action(order).hitTestable());
      await tester.pump();
      expect(rewardAdShows, skipAd ? 0 : index + 1);
      if (!skipAd) {
        expect(
          preferences.getDouble(balanceKey),
          closeTo(expectedBalance, .001),
        );
        await _sendRewardEvent(tester, 'Hidden');
      }
      await tester.pump();
      final earnings = find.byType(TPEarningsAnimation);
      expect(tester.widget<TPEarningsAnimation>(earnings).rewardLabel, offer);
      expectedBalance += double.parse(offer.substring(1));
      expect(preferences.getDouble(balanceKey), closeTo(expectedBalance, .001));
      await tester.pump(const Duration(milliseconds: 1700));
      await tester.pump(const Duration(milliseconds: 200));
      expect(earnings, findsNothing);
    }
    expect(preferences.getInt(deadlineKey), deadline.millisecondsSinceEpoch);
    expect(
      preferences.getInt(TPOnboardingManager.progressKey),
      TPOnboardingManager.completedProgress,
    );
  });

  testWidgets('The Home ad limit sends Spin Now to Dice', (tester) async {
    const initialBalance = 50.0;
    final balanceKey = TPLocalProvider.instance.tp_dolas_numberName;
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: TPOnboardingManager.completedProgress,
      balanceKey: initialBalance,
      'tp_ad_daily_impressions': [
        DateUtils.dateOnly(DateTime.now()).toIso8601String(),
        '5',
      ],
    });
    final risk = TPFKManger().fkModel;
    final savedBehavior = risk.ui.behavior;
    final savedLimit = risk.behavior.ad_daily_show;
    risk.ui.behavior = 1;
    risk.behavior.ad_daily_show = 5;
    addTearDown(() {
      risk.ui.behavior = savedBehavior;
      risk.behavior.ad_daily_show = savedLimit;
    });
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: TPOnboardingFlow(repeatAfterCompletion: false)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    await tester.tap(find.byKey(const ValueKey('tp-home-bubble-2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.text('Ad Limit Reached', findRichText: true), findsOneWidget);
    expect(rewardAdShows, 0);

    await tester.tap(find.widgetWithText(TPDialogButton, 'Spin Now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.byType(TPAccountDialog), findsNothing);
    expect(find.byType(TPDicePage), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getDouble(balanceKey),
      initialBalance,
    );
  });

  testWidgets(
    'Home ads distinguish offline and display failure, then reward on retry',
    (tester) async {
      const initialBalance = 95.50;
      final local = TPLocalProvider.instance;
      final deadline = DateTime.now().add(const Duration(minutes: 30));
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: TPOnboardingManager.completedProgress,
        local.tp_dolas_numberName: initialBalance,
        TPHomeProgress.timedBubbleReadyKey: deadline.millisecondsSinceEpoch,
      });
      final preferences = await SharedPreferences.getInstance();
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const TPApp());
      await tester.pump();
      await tester.pump(
        TPLaunchController.countdownDuration + const Duration(milliseconds: 16),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(seconds: 3));

      final shortClose = TPFKManger().fkModel.behavior.ad_short_close;
      final originalDuration = shortClose.duration;
      shortClose.duration = 20;
      addTearDown(() => shortClose.duration = originalDuration);

      const rewardOrders = [2, 4, 5];
      Finder bubble(int order) => find.byKey(ValueKey('tp-home-bubble-$order'));
      Finder rewardAmount(int order) => find.descendant(
        of: bubble(order),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is TPText &&
              (widget.text.startsWith(r'$') || widget.text.startsWith('+')),
        ),
      );
      String rewardLabel(int order) =>
          tester.widget<TPText>(rewardAmount(order)).text;
      double balance() => preferences.getDouble(local.tp_dolas_numberName)!;

      final labels = rewardOrders.map(rewardLabel).toList();
      final leftReward = double.parse(labels.first.substring(1));
      expect(leftReward, inInclusiveRange(2, 3));
      final chest = find.byWidgetPredicate(
        (widget) =>
            widget is TPImg &&
            widget.name == 'assets/image/home/tp_home_chest.png',
      );
      expect(
        tester.getRect(rewardAmount(5)).bottom,
        lessThan(tester.getRect(chest).top),
      );

      Future<void> playAd(int order) async {
        await _sendRewardEvent(tester, 'Loaded');
        await tester.tap(bubble(order));
        await tester.pump();
      }

      Future<void> finishAd(String expectedLabel) async {
        await _sendRewardEvent(tester, 'Hidden');
        await tester.pump();
        expect(
          tester
              .widget<TPEarningsAnimation>(find.byType(TPEarningsAnimation))
              .rewardLabel,
          expectedLabel,
        );
        await tester.pump(const Duration(milliseconds: 1700));
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(TPEarningsAnimation), findsNothing);
      }

      connectivity = 'none';
      rewardedAdReady = false;
      await tester.tap(bubble(2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      expect(
        find.text('No Network Currently', findRichText: true),
        findsOneWidget,
      );
      expect(find.byType(TPAccountDialog), findsOneWidget);
      expect(rewardAdShows, 0);
      expect(balance(), initialBalance);

      connectivity = 'wifi';
      rewardedAdReady = true;
      await _sendRewardEvent(tester, 'Loaded');
      await _retryAdNotice(tester);
      expect(find.byType(TPAccountDialog), findsNothing);
      expect(rewardAdShows, 1);
      await _sendRewardEvent(tester, 'DisplayFailed');
      await _sendRewardEvent(tester, 'Hidden');
      await tester.pump(const Duration(milliseconds: 650));
      expect(
        find.text('Quick Break—Back Soon !', findRichText: true),
        findsOneWidget,
      );
      expect(find.byType(TPAccountDialog), findsOneWidget);
      expect(balance(), initialBalance);
      expect(rewardOrders.map(rewardLabel), labels);

      await _sendRewardEvent(tester, 'Loaded');
      await _retryAdNotice(tester);
      expect(find.byType(TPAccountDialog), findsNothing);
      expect(rewardAdShows, 2);
      expect(balance(), initialBalance);
      await _sendRewardEvent(tester, 'Displayed');
      await finishAd(labels.first);
      expect(balance(), closeTo(initialBalance + leftReward, .001));
      await _sendRewardEvent(tester, 'Hidden');
      expect(balance(), closeTo(initialBalance + leftReward, .001));

      final rightLabel = TPPaymentConfig.money(99 - balance());
      expect(rewardOrders.map(rewardLabel), List.filled(3, rightLabel));
      await playAd(5);
      expect(rewardAdShows, 3);
      final beforeRightReward = balance();
      await _sendRewardEvent(tester, 'Displayed');
      await _sendRewardEvent(tester, 'ReceivedReward');
      expect(balance(), beforeRightReward);
      await finishAd(rightLabel);
      expect(balance(), 99);
      expect(rewardOrders.map(rewardLabel), ['+3', '+3', '+3']);
      expect(preferences.getInt(local.tp_ad_short_close_numberName) ?? 0, 0);
      expect(
        preferences.getInt(TPHomeProgress.timedBubbleReadyKey),
        deadline.millisecondsSinceEpoch,
      );
    },
  );

  testWidgets('Capped red apple bubbles animate after each rewarded ad', (
    tester,
  ) async {
    final local = TPLocalProvider.instance;
    const cap = TPHomeProgress.redAppleGoal;
    SharedPreferences.setMockInitialValues({
      TPOnboardingManager.progressKey: TPOnboardingManager.completedProgress,
      local.tp_dolas_numberName: 99.0,
      local.tp_pig_levelName: 1,
      local.tp_pig_level_indexName: cap.toDouble(),
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const TPApp());
    await tester.pump();
    await tester.pump(
      TPLaunchController.countdownDuration + const Duration(milliseconds: 16),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(seconds: 3));

    final reward = find.byType(TPAppleRewardDialog);
    final earnings = find.byType(TPEarningsAnimation);
    final button = find.descendant(
      of: reward,
      matching: find.widgetWithText(TPDialogButton, 'Continue'),
    );
    for (final (index, order) in [2, 5].indexed) {
      await _sendRewardEvent(tester, 'Loaded');
      await tester.tap(find.byKey(ValueKey('tp-home-bubble-$order')));
      await tester.pump();
      expect(rewardAdShows, index);
      final popup = tester.widget<TPAppleRewardDialog>(reward);
      expect(popup.requiresAd, isTrue);
      expect(popup.amount, inInclusiveRange(.10, .20));
      expect(popup.collected, cap);
      expect(
        find.descendant(of: reward, matching: find.byType(TPAdBadge)),
        findsOneWidget,
      );

      await tester.tap(button);
      await tester.pump();
      expect(rewardAdShows, index + 1);
      expect(reward, findsOneWidget);
      expect(earnings, findsNothing);
      await _sendRewardEvent(tester, 'Hidden');
      await tester.pump();
      expect(reward, findsNothing);
      final animation = tester.widget<TPEarningsAnimation>(earnings);
      expect(animation.appleAsset, TPHomeProgress.appleAsset(popup.stage));
      expect(animation.balanceBounds, isNotNull);
      expect(
        animation.rewardLabel,
        TPHomeProgress.rewardLabel(popup.stage, popup.amount),
      );
      expect(
        find.descendant(
          of: earnings,
          matching: find.text('10 / 10', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(preferences.getDouble(local.tp_pig_level_indexName), cap);
      await tester.pump(const Duration(milliseconds: 1700));
      await tester.pump(const Duration(milliseconds: 200));
      expect(earnings, findsNothing);
      expect(rewardAdShows, index + 1);
      expect(local.tp_pig_level_index, cap);
    }
  });

  testWidgets(
    'Rank closes details before ad errors and rewards an early close on retry',
    (tester) async {
      const initialBalance = 99.75;
      final local = TPLocalProvider.instance;
      SharedPreferences.setMockInitialValues({
        TPOnboardingManager.progressKey: TPOnboardingManager.completedProgress,
        local.tp_dolas_numberName: initialBalance,
        local.tp_pig_levelName: 1,
        local.tp_pig_level_indexName: 4.0,
      });
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const TPApp());
      await tester.pump();
      await tester.pump(
        TPLaunchController.countdownDuration + const Duration(milliseconds: 16),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(seconds: 3));

      final players = await TPUserDataManager.getPSUserData();
      final player = players.skip(3).take(7).firstWhere((p) => p.canSteal);
      final name = find.text(player.username, findRichText: true);
      await tester.scrollUntilVisible(name, 75);
      await Scrollable.ensureVisible(tester.element(name), alignment: .4);
      await tester.pump();
      expect(name.hitTestable(), findsOneWidget);
      final amountText = tester
          .widget<TPText>(
            find.byKey(ValueKey('tp-rank-reward-${player.username}')),
          )
          .text;
      final amount = double.parse(amountText.substring(1));
      expect(amount, inInclusiveRange(2, 3));
      Future<void> openRank() async {
        await tester.tap(name);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
      }

      Future<void> playRankAd() async {
        await _sendRewardEvent(tester, 'Loaded');
        await tester.tap(find.widgetWithText(TPDialogButton, 'Swipe Cash'));
        await tester.pump();
      }

      await openRank();
      final details = find.byType(TPRankedPlayerDialog);
      expect(details, findsOneWidget);
      expect(
        tester.widget<TPRankedPlayerDialog>(details).rewardDollars,
        amount,
      );
      final bubble = find.byKey(const ValueKey('tp-rank-cash-bubble'));
      expect(bubble, findsOneWidget);
      expect(
        find.descendant(
          of: bubble,
          matching: find.text(amountText, findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Total Earnings : ${TPPaymentConfig.money(player.totalEarning)}',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: details,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName ==
                    'assets/image/home/tp_home_ad.png',
          ),
        ),
        findsOneWidget,
      );

      List<double> laneOffsets() => [
        for (var lane = 1; lane <= 3; lane++)
          tester
              .widget<Transform>(
                find.byKey(ValueKey('tp-ranked-apple-bulletin-$lane')),
              )
              .transform
              .getTranslation()
              .x,
      ];
      final before = laneOffsets();
      await tester.pump(const Duration(milliseconds: 250));
      final moved = laneOffsets();
      for (var lane = 0; lane < 3; lane++) {
        expect(moved[lane], lessThan(before[lane]));
      }
      await tester.pump(const Duration(seconds: 18));
      final looped = laneOffsets();
      for (var lane = 0; lane < 3; lane++) {
        expect(looped[lane], closeTo(moved[lane], .01));
      }
      await tester.pump(const Duration(milliseconds: 250));
      final continued = laneOffsets();
      for (var lane = 0; lane < 3; lane++) {
        expect(continued[lane], lessThan(looped[lane]));
      }

      final preferences = await SharedPreferences.getInstance();
      await playRankAd();
      expect(rewardAdShows, 1);
      final swipe = find.widgetWithText(TPDialogButton, 'Swipe Cash');
      expect(swipe.hitTestable(), findsNothing);
      await _sendRewardEvent(tester, 'DisplayFailed');
      await tester.pump(const Duration(milliseconds: 650));
      final failure = find.text('Quick Break—Back Soon !', findRichText: true);
      expect(details, findsNothing);
      expect(failure, findsOneWidget);
      expect(find.byType(TPAccountDialog), findsOneWidget);
      expect(preferences.getDouble(local.tp_dolas_numberName), initialBalance);
      expect(
        (await TPRankStealSchedule.load(players)).canSteal(player),
        isTrue,
      );

      await _retryAdNotice(tester);
      expect(details, findsNothing);
      expect(failure, findsOneWidget);
      expect(find.byType(TPAccountDialog), findsOneWidget);
      expect(rewardAdShows, 1);
      expect(preferences.getDouble(local.tp_dolas_numberName), initialBalance);

      await _sendRewardEvent(tester, 'Loaded');
      await _retryAdNotice(tester);
      expect(rewardAdShows, 2);
      expect(find.byType(TPAccountDialog), findsNothing);
      await _sendRewardEvent(tester, 'Displayed');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      expect(details, findsNothing);
      expect(preferences.getDouble(local.tp_dolas_numberName), initialBalance);
      await _sendRewardEvent(tester, 'Hidden');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 200));
      expect(details, findsNothing);
      final earnings = tester.widget<TPEarningsAnimation>(
        find.byType(TPEarningsAnimation),
      );
      expect(earnings.rewardLabel, amountText);
      expect(earnings.appleAsset, isNull);
      final credited = initialBalance + amount;
      expect(
        preferences.getDouble(local.tp_dolas_numberName),
        closeTo(credited, .001),
      );
      expect(preferences.getDouble(local.tp_pig_level_indexName), 4.0);
      expect(
        (await TPRankStealSchedule.load(players)).canSteal(player),
        isFalse,
      );
      await _sendRewardEvent(tester, 'Hidden');
      expect(
        preferences.getDouble(local.tp_dolas_numberName),
        closeTo(credited, .001),
      );
    },
  );

  testWidgets('Home bubbles reveal in order and breathe after the reveal', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_bubbleTestApp());
    await tester.pump();

    for (var order = 0; order < 6; order++) {
      expect(_bubbleOpacity(tester, order), 0);
    }

    for (var current = 0; current < 6; current++) {
      await tester.pump(Duration(milliseconds: current == 0 ? 160 : 320));
      for (var order = 0; order < 6; order++) {
        expect(_bubbleOpacity(tester, order), order < current ? 1 : 0);
      }

      await tester.pump(const Duration(milliseconds: 40));
      expect(_bubbleOpacity(tester, current), inExclusiveRange(0, 1));

      if (current == 2) {
        await tester.tap(find.byKey(const ValueKey('tp-tab-dice')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await tester.tap(find.byKey(const ValueKey('tp-tab-tree')));
        await tester.pump();
        await tester.pump();
        expect(_bubbleOpacity(tester, current), isPositive);
        expect(_bubbleOpacity(tester, current + 1), 0);
      }
    }

    await tester.pump(const Duration(milliseconds: 340));
    final widths = List.generate(6, (order) {
      expect(_bubbleOpacity(tester, order), 1);
      return tester.getRect(_bubbleArt(order)).width;
    });

    await tester.pump(const Duration(milliseconds: 350));
    for (var order = 0; order < 6; order++) {
      expect(
        tester.getRect(_bubbleArt(order)).width,
        isNot(closeTo(widths[order], 0.05)),
      );
    }
  });

  testWidgets('Home collects three birds before the chest awards cash', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'tp_dolas_number': 75.0});
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_bubbleTestApp());
    await tester.pump();

    final balanceFill = find.byKey(const ValueKey('tp-home-balance-fill'));
    final bird = find.byKey(const ValueKey('tp-home-collect-bird'));
    final sprite = find.byKey(const ValueKey('tp-home-bird-sprite'));
    final guide = find.byKey(const ValueKey('tp-home-bird-tap-guide'));
    final wing = find.byKey(const ValueKey('tp-home-bird-wing'));
    final chest = find.byKey(const ValueKey('tp-home-bird-chest'));
    final chestShake = find.byKey(const ValueKey('tp-home-bird-chest-shake'));
    final marker = find.byKey(const ValueKey('tp-home-reward-bird'));
    final fill = find.byKey(const ValueKey('tp-home-reward-fill'));
    final hint = find.text('Reward ready to claim', findRichText: true);
    final preferences = await SharedPreferences.getInstance();
    Finder caption(int percentage) => find.text(
      'Collect $percentage% Golden Bird to claim your reward',
      findRichText: true,
    );
    Finder count(int birds) => find.text('$birds/3', findRichText: true);
    expect(tester.getSize(balanceFill).width, 0);
    expect(bird, findsNothing);
    expect(find.text('0%'), findsWidgets);
    expect(caption(0), findsOneWidget);
    expect(count(0), findsOneWidget);
    expect(chest.hitTestable(), findsNothing);

    await tester.pump(const Duration(milliseconds: 600));
    expect(
      tester.getSize(balanceFill).width,
      allOf(isPositive, lessThan(242.25)),
    );

    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.getSize(balanceFill).width, closeTo(242.25, 0.1));
    expect(find.text('75%'), findsWidgets);
    await tester.pump(const Duration(seconds: 119));
    final start = tester.getCenter(sprite);
    final tree = tester.getRect(find.byType(TPHomeTree));
    final homeTop = tester.getTopLeft(find.byType(TPHomePage)).dy;
    expect(start.dx, closeTo(36, 1));
    expect(start.dy - homeTop, closeTo(50 + 29, 1));
    expect(hint, findsNothing);
    expect(bird.hitTestable(), findsNothing);
    expect(guide, findsNothing);

    final raisedWing = tester.widget<Transform>(wing).transform;
    await tester.pump(const Duration(milliseconds: 125));
    expect(tester.widget<Transform>(wing).transform, isNot(raisedWing));
    await tester.pump(const Duration(milliseconds: 275));
    expect(tester.getCenter(sprite).dx, greaterThan(start.dx));
    expect(tester.getCenter(sprite).dy, greaterThan(start.dy));
    expect(hint, findsNothing);

    await tester.pump(const Duration(milliseconds: 1100));
    final landed = tester.getRect(sprite);
    expect(landed.left, closeTo(118, 2));
    expect(landed.right, lessThan(tree.center.dx));
    expect(landed.bottom, closeTo(tree.bottom, 7));
    expect(hint, findsOneWidget);
    expect(wing, findsNothing);
    expect(guide, findsOneWidget);
    expect(guide.hitTestable(), findsNothing);
    expect(tester.getTopLeft(hint).dy, greaterThan(landed.bottom));
    expect(bird.hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 40));
    expect(tester.getRect(sprite), landed);
    await tester.tap(chest, warnIfMissed: false);
    await tester.pump();
    expect(bird.hitTestable(), findsOneWidget);
    expect(count(0), findsOneWidget);

    await tester.tap(bird);
    await tester.pump();
    expect(bird.hitTestable(), findsNothing);
    expect(guide, findsNothing);
    expect(caption(0), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 530));
    expect(
      (tester.getCenter(sprite) - tester.getCenter(marker)).distance,
      lessThan(15),
    );
    await tester.pump(const Duration(milliseconds: 60));
    expect(bird, findsNothing);
    expect(hint, findsNothing);
    expect(caption(33), findsOneWidget);
    final richCaption = tester.widget<RichText>(caption(33)).text;
    final textRuns = <TextSpan>[];
    richCaption.visitChildren((span) {
      if (span is TextSpan) textRuns.add(span);
      return true;
    });
    expect(
      textRuns.singleWhere((span) => span.text == '33%').style?.color,
      const Color(0xFF129272),
    );
    expect(count(1), findsOneWidget);
    expect(preferences.getInt(TPHomeProgress.birdsCollectedKey), 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getSize(fill).width, allOf(isPositive, lessThan(209 / 3)));
    await tester.pump(const Duration(milliseconds: 240));
    expect(tester.getSize(fill).width, closeTo(209 / 3, 0.1));

    await tester.pump(
      const Duration(seconds: 120) - const Duration(milliseconds: 441),
    );
    expect(bird, findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    expect(sprite, findsOneWidget);
    for (final (collected, percentage) in [(2, 67), (3, 100)]) {
      if (collected > 2) await tester.pump(const Duration(seconds: 120));
      await tester.pump(const Duration(milliseconds: 1500));
      expect(guide, findsNothing);
      await tester.tap(bird);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(count(collected), findsOneWidget);
      expect(caption(percentage), findsOneWidget);
      expect(preferences.getInt(TPHomeProgress.birdsCollectedKey), collected);
      expect(
        chest.hitTestable(),
        collected == 3 ? findsOneWidget : findsNothing,
      );
      expect(preferences.getDouble('tp_dolas_number'), 75.0);
      expect(find.byType(TPEarningsAnimation), findsNothing);
    }

    expect(chest.hitTestable(), findsOneWidget);
    expect(hint, findsOneWidget);
    final shakes = <double>[];
    for (var frame = 0; frame < 16; frame++) {
      await tester.pump(const Duration(milliseconds: 200));
      shakes.add(tester.widget<Transform>(chestShake).transform.entry(1, 0));
    }
    expect(shakes, contains(predicate<double>((sine) => sine.abs() > .01)));
    await tester.pump(const Duration(seconds: 120));
    expect(bird, findsNothing);
    await tester.tap(chest);
    await tester.pump();
    expect(preferences.getInt(TPHomeProgress.birdsCollectedKey), 0);
    final balance = preferences.getDouble('tp_dolas_number')!;
    expect(balance, inInclusiveRange(80, 83));
    final reward = tester.widget<TPEarningsAnimation>(
      find.byType(TPEarningsAnimation),
    );
    expect(reward.rewardLabel, TPPaymentConfig.money(balance - 75));
    expect(reward.appleAsset, isNull);
    expect(find.byType(TPAppleRewardDialog), findsNothing);
    expect(rewardAdShows, 0);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(count(0), findsOneWidget);
    expect(chest.hitTestable(), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_bubbleTestApp());
    await tester.pump();
    await tester.pump(const Duration(seconds: 120));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(bird.hitTestable(), findsOneWidget);
    expect(guide, findsNothing);
  });

  for (final (savedBirds, level, startingApples, minimum, maximum, sprite) in [
    (4, 1, 0.0, 3.0, 3.0, 'red_apple'),
    (4, 2, 0.0, 1.0, 1.0, 'gold_apple'),
    (3, 1, 10.0, .10, .20, 'red_apple'),
    (3, 2, 5.0, .05, .10, 'gold_apple'),
  ]) {
    testWidgets(
      'A chest restored from $savedBirds birds animates $sprite with $startingApples apples',
      (tester) async {
        final local = TPLocalProvider.instance;
        SharedPreferences.setMockInitialValues({
          TPHomeProgress.birdsCollectedKey: savedBirds,
          local.tp_dolas_numberName: 99.0,
          local.tp_pig_levelName: level,
          local.tp_pig_level_indexName: startingApples,
        });
        final preferences = await SharedPreferences.getInstance();
        await tester.binding.setSurfaceSize(const Size(375, 812));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(_bubbleTestApp());
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));

        final chest = find.byKey(const ValueKey('tp-home-bird-chest'));
        expect(find.text('3/3', findRichText: true), findsOneWidget);
        expect(chest.hitTestable(), findsOneWidget);
        await tester.tap(chest);
        await tester.pump();
        final earnings = find.byType(TPEarningsAnimation);
        final reward = tester.widget<TPEarningsAnimation>(earnings);
        expect(reward.appleAsset, 'assets/image/dialog/event/$sprite.png');
        final prize = double.parse(reward.rewardLabel);
        expect(prize, inInclusiveRange(minimum, maximum));
        expect(find.byType(TPAppleRewardDialog), findsNothing);
        expect(preferences.getDouble(local.tp_dolas_numberName), 99.0);
        expect(
          preferences.getDouble(local.tp_pig_level_indexName),
          startingApples == 0 ? prize : startingApples,
        );
        expect(preferences.getInt(TPHomeProgress.birdsCollectedKey), 0);
        expect(rewardAdShows, 0);

        await tester.pump(const Duration(milliseconds: 1700));
        await tester.pump(const Duration(milliseconds: 220));
        expect(earnings, findsNothing);
        expect(find.byType(TPAppleRewardDialog), findsNothing);
        expect(rewardAdShows, 0);
        expect(chest.hitTestable(), findsNothing);
        expect(find.text('0/3', findRichText: true), findsOneWidget);
        expect(preferences.getInt(TPHomeProgress.birdsCollectedKey), 0);
      },
    );
  }

  testWidgets('Reduced motion shows all six home bubbles immediately', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'tp_dolas_number': 75.0});
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(_bubbleTestApp());
    await tester.pump();

    expect(
      tester.getSize(find.byKey(const ValueKey('tp-home-balance-fill'))).width,
      closeTo(242.25, 0.1),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('tp-home-reward-fill'))).width,
      0,
    );

    expect(find.text('Event', findRichText: true), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is TPImg &&
            widget.name == 'assets/image/home/tp_home_chest.png',
      ),
      findsOneWidget,
    );

    final widths = List.generate(6, (order) {
      expect(_bubbleOpacity(tester, order), 1);
      return tester.getRect(_bubbleArt(order)).width;
    });

    await tester.pump(const Duration(milliseconds: 1100));
    for (var order = 0; order < 6; order++) {
      expect(tester.getRect(_bubbleArt(order)).width, widths[order]);
    }

    await tester.pump(const Duration(seconds: 119));
    final bird = find.byKey(const ValueKey('tp-home-collect-bird'));
    expect(bird.hitTestable(), findsOneWidget);
    expect(
      find.text('Reward ready to claim', findRichText: true),
      findsOneWidget,
    );
  });

  for (final size in [
    const Size(320, 568),
    const Size(430, 932),
    const Size(800, 1024),
  ]) {
    testWidgets(
      'Launch and home controls fit at ${size.width}×${size.height}',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          TPOnboardingManager.progressKey:
              TPOnboardingManager.completedProgress,
        });
        await tester.binding.setSurfaceSize(size);
        tester.view.devicePixelRatio = 1;
        const systemInsets = FakeViewPadding(top: 24, bottom: 28);
        tester.view.padding = systemInsets;
        tester.view.viewPadding = systemInsets;
        addTearDown(() async {
          await tester.binding.setSurfaceSize(null);
          tester.view.resetDevicePixelRatio();
          tester.view.resetPadding();
          tester.view.resetViewPadding();
        });

        await tester.pumpWidget(const TPApp());
        await tester.pump();
        expect(_launchLoading, findsOneWidget);
        final labelBounds = tester.getRect(_launchLoading);
        expect(labelBounds.left, greaterThanOrEqualTo(0));
        expect(labelBounds.right, lessThanOrEqualTo(size.width));
        expect(labelBounds.top, greaterThanOrEqualTo(24));
        expect(labelBounds.bottom, lessThanOrEqualTo(size.height - 28));
        await tester.pump(
          TPLaunchController.countdownDuration +
              const Duration(milliseconds: 16),
        );
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump();
        expect(find.byType(TPHomePage), findsOneWidget);

        final lastRank = find.text('6', findRichText: true);
        final homeScroll = find.descendant(
          of: find.byKey(const PageStorageKey('tp-home-scroll')),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(lastRank, 130, scrollable: homeScroll);
        await tester.pump();
        expect(lastRank.hitTestable(), findsOneWidget);

        for (final (tab, actionKey) in [
          ('dice', 'tp-dice-throw'),
          ('quiz', 'tp-quiz-answer-b'),
          ('cash', 'tp-cash-withdraw'),
        ]) {
          final tabButton = find.byKey(ValueKey('tp-tab-$tab'));
          final bounds = tester.getRect(tabButton);
          expect(bounds.width, greaterThanOrEqualTo(48));
          expect(bounds.height, greaterThanOrEqualTo(48));
          expect(bounds.bottom, lessThanOrEqualTo(size.height - 28));
          await tester.tap(tabButton.hitTestable());
          await tester.pump();
          expect(find.byKey(ValueKey('tp-page-$tab')), findsOneWidget);

          final action = find.byKey(ValueKey(actionKey));
          await tester.pump(const Duration(milliseconds: 350));
          expect(action, findsOneWidget);
          await tester.ensureVisible(action);
          await tester.pump();
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.getRect(action).bottom, lessThanOrEqualTo(bounds.top));
        }
      },
    );
  }
}

Future<void> _showOnboardingStep(WidgetTester tester, int step) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 370));
  expect(find.byKey(ValueKey('tp-onboarding-step-$step')), findsOneWidget);
}

void _disableAnimations(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> _claimFirstCheckIn(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  final claim = find.text('Claim');
  expect(claim.hitTestable(), findsOneWidget);
  await tester.tap(claim);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  expect(find.byType(TPDiceDialog), findsNothing);
  expect(
    TPDailyCheckIn.hasStarted(await SharedPreferences.getInstance()),
    isTrue,
  );
}

Future<void> _retryAdNotice(WidgetTester tester) async {
  await tester.tap(
    find.widgetWithText(TPDialogButton, 'Try Again').hitTestable(),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 650));
}

Future<void> _sendRewardEvent(WidgetTester tester, String event) async {
  final unit = TPPigAds().psPigAdModel!.rv
      .firstWhere((unit) => unit.platform == 'cloudx')
      .unitId;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'cloudx_flutter_sdk',
    const StandardMethodCodec().encodeMethodCall(
      MethodCall('OnRewarded${event}Event', {
        'adUnitId': unit,
        'ad': {
          'adUnitId': unit,
          'adFormat': 'rewarded',
          'networkName': 'mock',
          'revenue': 0.01,
        },
        'reward': {'label': 'reward', 'amount': 1},
      }),
    ),
    (_) {},
  );
  await tester.pump();
}

Future<void> _answerGuideQuestions(
  WidgetTester tester, {
  bool chooseOtherAnswer = false,
}) async {
  final questions = await _loadQuizQuestions(tester);
  final guidedQuestions = questions.take(TPOnboardingManager.quizQuestionCount);
  final preferences = await SharedPreferences.getInstance();
  final dialog = find.byType(TPQuizDialog);
  final claim = find.byKey(const ValueKey('tp-quiz-dialog-claim'));
  final earnings = find.byType(TPEarningsAnimation);
  Finder answer(int index) =>
      find.byKey(ValueKey('tp-quiz-answer-${index == 0 ? 'a' : 'b'}'));

  for (final (answered, question) in guidedQuestions.indexed) {
    _expectGuidedQuizProgress(tester, answered);
    expect(find.text(question.prompt), findsOneWidget);
    final index = chooseOtherAnswer
        ? 1 - question.correctIndex
        : question.correctIndex;
    final balanceBeforeAnswer = preferences.getDouble('tp_dolas_number') ?? 0;
    await tester.tap(answer(index).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    final feedback = tester.widget<TPQuizAnswerResult>(
      find.byType(TPQuizAnswerResult),
    );
    expect(feedback.answer, question.options[index]);
    expect(feedback.correct, isTrue);
    expect(claim.hitTestable(), findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.byType(TPAdBadge)),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('tp-quiz-reward-close')), findsNothing);
    final amount = tester.widget<TPQuizDialog>(dialog).rewardAmount;
    expect(amount, inInclusiveRange(8, 12));
    expect(preferences.getDouble('tp_dolas_number') ?? 0, balanceBeforeAnswer);
    _expectGuidedQuizProgress(tester, answered);

    await tester.tap(claim);
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<TPEarningsAnimation>(earnings).rewardLabel,
      TPPaymentConfig.money(amount),
    );
    expect(
      preferences.getDouble('tp_dolas_number'),
      closeTo(balanceBeforeAnswer + amount, .001),
    );
    expect(find.text(question.prompt), findsOneWidget);
    _expectGuidedQuizProgress(tester, answered);
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pump(const Duration(milliseconds: 250));
    expect(earnings, findsNothing);
    expect(TPDiceProgress.instance.quizCorrectAnswers, answered + 1);
  }
}

Future<List<TPQuizQuestion>> _loadQuizQuestions(WidgetTester tester) async {
  final questions = await tester.runAsync(() async {
    final data = await rootBundle.load(TPQuizQuestionBank.asset);
    return TPQuizQuestionBank.decode(Uint8List.sublistView(data));
  });
  return questions!;
}

void _expectGuidedQuizProgress(WidgetTester tester, int expected) {
  final progress = find.byKey(const ValueKey('tp-quiz-dice-progress'));
  expect(
    tester.widget<TPText>(progress).text,
    '$expected/${TPDiceProgress.correctAnswersPerThrow}',
  );
  expect(TPDiceProgress.instance.quizCorrectAnswers, expected);
  expect(TPDiceProgress.instance.throwsLeft, TPDiceProgress.initialThrows);
}

Widget _bubbleTestApp() =>
    MaterialApp(home: TPMainTabPage(homeBuilder: (_) => const TPHomePage()));

Finder _bubbleArt(int order) => find.descendant(
  of: find.byKey(ValueKey('tp-home-bubble-$order')),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is TPImg && widget.name.endsWith('/tp_home_button_back.png'),
  ),
);

double _bubbleOpacity(WidgetTester tester, int order) {
  final opacity = find.ancestor(
    of: _bubbleArt(order),
    matching: find.byType(Opacity),
  );
  return opacity.evaluate().isEmpty
      ? 1
      : tester.widget<Opacity>(opacity.first).opacity;
}
