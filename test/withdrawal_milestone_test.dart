import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPBase/TPWithdrawalMilestonePrompt.dart';
import 'package:treeperks/TPDialog/TPEventDialogs.dart';
import 'package:treeperks/TPGuide/TPOnboardingFlow.dart';
import 'package:treeperks/TPGuide/TPOnboardingManager.dart';
import 'package:treeperks/TPMainVC/TPQuizPage.dart';
import 'package:treeperks/TPTool/TPDailyCheckIn.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';

const _banner = TPEventDialogKind.firstWithdrawal;
const _encouragement = TPEventDialogKind.withdrawalEncouragement;
const _secure = TPEventDialogKind.secureWinnings;
const _payment = TPEventDialogKind.paymentInformation;
final _regularQuiz = find
    .byWidgetPredicate((widget) => widget is TPQuizPage && !widget.isOnboarding)
    .hitTestable();

void main() {
  testWidgets(r'The $40 and $70 withdrawal prompts offer local payment setup', (
    tester,
  ) async {
    final preferences = await _prepare(tester, balance: 39.95);
    await _mount(tester);

    await _setBalance(tester, preferences, 40);
    expect(_event(_banner), findsOneWidget);
    await _elapse(tester, const Duration(milliseconds: 1999));
    expect(_event(_banner), findsOneWidget);
    expect(_event(_encouragement), findsNothing);
    await _elapse(tester, const Duration(milliseconds: 1));
    expect(_event(_banner), findsNothing);
    expect(_event(_encouragement), findsOneWidget);
    await _elapse(tester, const Duration(milliseconds: 1799));
    expect(_event(_secure), findsNothing);
    await _elapse(tester, const Duration(milliseconds: 1));
    expect(_event(_secure), findsOneWidget);

    await tester.tap(find.text('Later On', findRichText: true));
    await _elapse(tester, Duration.zero);
    expect(_event(_secure), findsNothing);
    expect(_event(_payment), findsNothing);
    expect(
      preferences.getInt(TPWithdrawalMilestonePrompt.handledThresholdKey),
      40,
    );

    await _setBalance(tester, preferences, 69.99);
    expect(_event(_banner), findsNothing);
    await _setBalance(tester, preferences, 70.01);
    expect(_event(_banner), findsOneWidget);
    await _elapse(tester, const Duration(seconds: 2));
    expect(_event(_encouragement), findsOneWidget);
    await _elapse(tester, const Duration(milliseconds: 1800));
    expect(_event(_secure), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tp-event-secure-winnings')));
    await _elapse(tester, Duration.zero);
    expect(_event(_payment), findsOneWidget);

    final submit = find.byKey(const ValueKey('tp-event-payment-submit'));
    await tester.tap(submit);
    await _elapse(tester, Duration.zero);
    expect(_event(_payment), findsOneWidget);
    expect(
      preferences.getString(TPLocalProvider.instance.tp_account_idName),
      isNull,
    );

    await tester.tap(find.byKey(const ValueKey('tp-event-payment-cashApp')));
    await tester.enterText(
      find.byKey(const ValueKey('tp-event-payment-account')),
      ' 5550000100 ',
    );
    await tester.tap(submit);
    await _elapse(tester, Duration.zero);
    expect(_event(_payment), findsNothing);
    final local = TPLocalProvider.instance;
    expect(preferences.getString(local.tp_account_idName), '5550000100');
    expect(preferences.getInt(local.tp_account_seled_indexName), 1);
    expect(
      preferences.getInt(TPWithdrawalMilestonePrompt.handledThresholdKey),
      70,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(tester);
    await _setBalance(tester, preferences, 39);
    await _setBalance(tester, preferences, 72);
    expect(_event(_banner), findsNothing);
  });

  testWidgets('An existing payment account only sees the threshold banner', (
    tester,
  ) async {
    final preferences = await _prepare(
      tester,
      balance: 49,
      extra: {
        TPLocalProvider.instance.tp_account_idName: 'player@example.test',
      },
    );
    await _mount(tester);
    expect(_event(_banner), findsNothing);

    await _setBalance(tester, preferences, 70);
    expect(_event(_banner), findsOneWidget);
    await _elapse(tester, const Duration(seconds: 2));
    expect(_event(_banner), findsNothing);
    expect(_event(_encouragement), findsNothing);
    expect(_event(_secure), findsNothing);
    expect(
      preferences.getInt(TPWithdrawalMilestonePrompt.handledThresholdKey),
      70,
    );
  });

  testWidgets(
    'A stale in-memory balance does not trigger the withdrawal prompt',
    (tester) async {
      await _prepare(tester, balance: 72);
      final local = TPLocalProvider.instance;
      SharedPreferences.setMockInitialValues({local.tp_dolas_numberName: 0.0});
      final preferences = await SharedPreferences.getInstance();
      expect(local.tp_dolas_number, 72);

      await _mount(tester);
      await _elapse(tester, const Duration(seconds: 2));
      expect(_event(_banner), findsNothing);
      expect(_event(_encouragement), findsNothing);
      expect(
        preferences.getInt(TPWithdrawalMilestonePrompt.handledThresholdKey),
        0,
      );
    },
  );

  testWidgets('A threshold prompt waits until the current dialog closes', (
    tester,
  ) async {
    final preferences = await _prepare(tester, balance: 39);
    await _mount(tester);
    final context = tester.element(find.byType(Scaffold));
    final dialog = showGeneralDialog<void>(
      context: context,
      transitionDuration: Duration.zero,
      pageBuilder: (context, _, _) => AlertDialog(
        content: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close existing reward'),
        ),
      ),
    );
    await _elapse(tester, Duration.zero);

    await _setBalance(tester, preferences, 41);
    expect(_event(_banner), findsNothing);
    await tester.tap(find.text('Close existing reward'));
    await dialog;
    await _elapse(tester, Duration.zero);
    expect(_event(_banner), findsOneWidget);
    await _elapse(tester, const Duration(seconds: 2));
    await _elapse(tester, const Duration(milliseconds: 1800));
    await tester.tap(find.text('Later On', findRichText: true));
    await _elapse(tester, Duration.zero);
    expect(_event(_secure), findsNothing);
  });

  testWidgets(r'Earn Now opens Quiz before the pending $40 prompt', (
    tester,
  ) async {
    final preferences = await _prepare(
      tester,
      balance: 39.50,
      extra: {TPOnboardingManager.progressKey: 11},
    );
    await _mountLiveOnboarding(tester);
    final verification = find.byKey(const ValueKey('tp-onboarding-step-11'));
    final advertiser = find.byKey(const ValueKey('tp-onboarding-step-12'));
    final notice = find.byKey(const ValueKey('tp-onboarding-step-13'));
    expect(verification, findsOneWidget);
    expect(TPOnboardingManager.hasCompleted(preferences), isFalse);

    expect(await TPHomeProgress.grantRankDollars(.50), .50);
    await _elapse(tester, Duration.zero);
    expect(_event(_banner), findsNothing);
    expect(
      preferences.getInt(TPWithdrawalMilestonePrompt.handledThresholdKey),
      0,
    );

    await tester.tap(find.byKey(const ValueKey('tp-onboarding-next-11')));
    await _elapse(tester, Duration.zero);
    expect(advertiser, findsOneWidget);
    expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
    expect(_event(_banner), findsNothing);

    await tester.tapAt(const Offset(28, 700));
    await _elapse(tester, Duration.zero);
    expect(advertiser, findsNothing);
    expect(notice, findsOneWidget);
    expect(preferences.getInt(TPOnboardingManager.progressKey), 13);
    expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
    expect(_event(_banner), findsNothing);

    await tester.tap(find.byKey(const ValueKey('tp-onboarding-next-13')));
    await _elapse(tester, Duration.zero);
    expect(notice, findsNothing);
    expect(TPOnboardingManager.hasCompleted(preferences), isTrue);
    expect(_regularQuiz, findsOneWidget);
    await _elapse(tester, const Duration(seconds: 2));
    expect(_event(_banner), findsNothing);

    expect(await TPHomeProgress.grantRankDollars(.01), .01);
    await _elapse(tester, Duration.zero);
    expect(_event(_banner), findsOneWidget);
    await _elapse(tester, const Duration(seconds: 2));
    expect(_event(_encouragement), findsOneWidget);
    await _elapse(tester, const Duration(milliseconds: 1800));
    expect(_event(_secure), findsOneWidget);

    await tester.tap(find.text('Later On', findRichText: true));
    await _elapse(tester, Duration.zero);
    expect(_event(_secure), findsNothing);
    expect(
      preferences.getInt(TPWithdrawalMilestonePrompt.handledThresholdKey),
      40,
    );
  });

  testWidgets(
    r'Earn Now opens Quiz before the pending $70 prompt for a saved account',
    (tester) async {
      final preferences = await _prepare(
        tester,
        balance: 69.50,
        extra: {
          TPOnboardingManager.progressKey: 12,
          TPWithdrawalMilestonePrompt.handledThresholdKey: 40,
          TPLocalProvider.instance.tp_account_idName: 'player@example.test',
        },
      );
      await _mountLiveOnboarding(tester);
      final advertiser = find.byKey(const ValueKey('tp-onboarding-step-12'));
      final notice = find.byKey(const ValueKey('tp-onboarding-step-13'));
      expect(advertiser, findsOneWidget);
      expect(TPOnboardingManager.hasCompleted(preferences), isFalse);

      expect(await TPHomeProgress.grantRankDollars(.50), .50);
      await _elapse(tester, const Duration(milliseconds: 1999));
      expect(advertiser, findsOneWidget);
      expect(_event(_banner), findsNothing);

      await _elapse(tester, const Duration(milliseconds: 1));
      expect(advertiser, findsNothing);
      expect(notice, findsOneWidget);
      expect(preferences.getInt(TPOnboardingManager.progressKey), 13);
      expect(_event(_banner), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await _mountLiveOnboarding(tester);
      expect(notice, findsOneWidget);
      expect(TPOnboardingManager.hasCompleted(preferences), isFalse);
      expect(_event(_banner), findsNothing);

      await tester.tap(find.byKey(const ValueKey('tp-onboarding-next-13')));
      await _elapse(tester, Duration.zero);
      expect(notice, findsNothing);
      expect(TPOnboardingManager.hasCompleted(preferences), isTrue);
      expect(_regularQuiz, findsOneWidget);
      await _elapse(tester, const Duration(seconds: 2));
      expect(_event(_banner), findsNothing);

      expect(await TPHomeProgress.grantRankDollars(.01), .01);
      await _elapse(tester, Duration.zero);
      expect(_event(_banner), findsOneWidget);
      await _elapse(tester, const Duration(seconds: 2));
      expect(_event(_banner), findsNothing);
      expect(_event(_encouragement), findsNothing);
      expect(_event(_secure), findsNothing);
      expect(_event(_payment), findsNothing);
      expect(
        preferences.getInt(TPWithdrawalMilestonePrompt.handledThresholdKey),
        70,
      );
    },
  );

  testWidgets('A single payout crossing both thresholds presents one prompt', (
    tester,
  ) async {
    final preferences = await _prepare(
      tester,
      balance: 35,
      extra: {
        TPOnboardingManager.progressKey: TPOnboardingManager.completedProgress,
      },
    );
    await _mountLiveOnboarding(tester);

    expect(await TPHomeProgress.grantRankDollars(37), 37);
    await _elapse(tester, Duration.zero);
    expect(_event(_banner), findsOneWidget);
    await _elapse(tester, const Duration(seconds: 2));
    await _elapse(tester, const Duration(milliseconds: 1800));
    expect(_event(_secure), findsOneWidget);
    await tester.tap(find.text('Later On', findRichText: true));
    await _elapse(tester, Duration.zero);
    expect(
      preferences.getInt(TPWithdrawalMilestonePrompt.handledThresholdKey),
      70,
    );
    expect(_event(_banner), findsNothing);
  });
}

Future<void> _mountLiveOnboarding(WidgetTester tester) async {
  final preferences = await SharedPreferences.getInstance();
  await TPDailyCheckIn.claim(preferences, DateTime.now());
  await tester.pumpWidget(
    const MaterialApp(home: TPOnboardingFlow(repeatAfterCompletion: false)),
  );
  await _elapse(tester, Duration.zero);
  expect(find.byType(TPWithdrawalMilestonePrompt), findsOneWidget);
}

Future<SharedPreferences> _prepare(
  WidgetTester tester, {
  required double balance,
  Map<String, Object> extra = const {},
}) async {
  final local = TPLocalProvider.instance;
  SharedPreferences.setMockInitialValues({
    local.tp_dolas_numberName: balance,
    ...extra,
  });
  final preferences = await SharedPreferences.getInstance();
  local.restoreDollarBalance(preferences);
  local.restorePaymentSelection(preferences);
  await tester.binding.setSurfaceSize(const Size(375, 812));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  return preferences;
}

Future<void> _mount(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(
      home: TPWithdrawalMilestonePrompt(enabled: true, child: Scaffold()),
    ),
  );
  await _elapse(tester, Duration.zero);
}

Future<void> _setBalance(
  WidgetTester tester,
  SharedPreferences preferences,
  double balance,
) async {
  final local = TPLocalProvider.instance;
  await preferences.setDouble(local.tp_dolas_numberName, balance);
  local.restoreDollarBalance(preferences);
  await _elapse(tester, Duration.zero);
}

Future<void> _elapse(WidgetTester tester, Duration duration) async {
  await tester.pump(duration);
  await tester.pump();
}

Finder _event(TPEventDialogKind kind) => find.byWidgetPredicate(
  (widget) => widget is TPEventDialog && widget.kind == kind,
  description: kind.name,
);
