import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPBase/TPTabBar.dart';
import 'package:treeperks/TPDialog/TPAccountDialogs.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPMainVC/TPCashPage.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';

void main() {
  testWidgets(
    'Withdrawal notice checks the selected amount and opens Quiz or Dice',
    (tester) async {
      final local = TPLocalProvider.instance;
      SharedPreferences.setMockInitialValues({
        local.tp_dolas_numberName: 100.0,
        local.tp_account_seled_indexName: 0,
      });
      final preferences = await SharedPreferences.getInstance();
      local.restoreDollarBalance(preferences);
      local.restorePaymentSelection(preferences);
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: TPMainTabPage(
            homeBuilder: (_) => const SizedBox.shrink(),
            requestedTab: TPTab.cash,
            pageBuilders: {
              TPTab.cash: (selectTab) => TPCashPage(
                onQuiz: () => selectTab(TPTab.quiz),
                onDice: () => selectTab(TPTab.dice),
              ),
              TPTab.quiz: (_) => const Text('Quiz destination'),
              TPTab.dice: (_) => const Text('Dice destination'),
            },
          ),
        ),
      );

      final notice = find.byWidgetPredicate(
        (widget) =>
            widget is TPAccountDialog &&
            widget.kind == TPAccountDialogKind.insufficientWithdrawal,
      );
      final withdraw = find.byKey(const ValueKey('tp-cash-withdraw'));
      Future<void> tapWithdraw() async {
        await tester.ensureVisible(withdraw);
        await tester.tap(withdraw.hitTestable());
        await tester.pumpAndSettle();
      }

      await tapWithdraw();
      expect(notice, findsNothing);
      expect(find.text('Withdrawal is currently unavailable.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      final higherTier = find.byKey(const ValueKey('tp-cash-method-1-1'));
      await tester.ensureVisible(higherTier);
      await tester.tap(higherTier.hitTestable());
      await tester.pumpAndSettle();
      await tapWithdraw();
      expect(notice, findsOneWidget);
      await tester.tap(find.byType(TPDialogCloseButton));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      expect(find.byType(TPCashPage), findsOneWidget);

      await tapWithdraw();
      await tester.tap(find.text('Spin Now', findRichText: true));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      expect(find.byType(TPCashPage), findsNothing);
      expect(
        find.textContaining(RegExp(r'^(Quiz|Dice) destination$')),
        findsOneWidget,
      );
      expect(preferences.getDouble(local.tp_dolas_numberName), 100);
    },
  );
}
