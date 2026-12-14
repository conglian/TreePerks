import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPDialog/TPAccountDialogs.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPMainVC/TPHomePage.dart';
import 'package:treeperks/TPMainVC/TPHomeTree.dart';
import 'package:treeperks/TPTool/TPHomeProgress.dart';
import 'package:treeperks/TPTool/TPImg.dart';
import 'package:treeperks/TPTool/TPPaymentConfig.dart';
import 'package:treeperks/TPTool/TPRankData.dart';
import 'package:treeperks/TPTool/TPText.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Home replaces a fifteen-player cache and displays all 56 players',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final previous = TPUserDataManager.generatePSUserData().take(15).toList();
      await TPUserDataManager.savePSUserData(previous);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TPHomePage())),
      );
      await tester.pump();
      final players = await TPUserDataManager.getPSUserData();
      await tester.pump();

      expect(players, hasLength(56));
      expect(await TPUserDataManager.loadPSUserData(), hasLength(56));
      expect(
        players.map((player) => player.avatarAsset).toSet(),
        hasLength(56),
      );
      expect(players.map((player) => player.username).toSet(), hasLength(56));
      expect(
        players.map((p) => p.username),
        everyElement(matches(RegExp(r'^Player_[a-zA-Z0-9]{6}$'))),
      );
      final earnings = players.map((player) => player.totalEarning).toList();
      expect(earnings, [...earnings]..sort((a, b) => b.compareTo(a)));
      expect(
        earnings.take(3),
        everyElement(greaterThan(TPPaymentConfig.firstWithdrawalAmount)),
      );
      expect(
        earnings.skip(3),
        everyElement(
          inInclusiveRange(60, TPPaymentConfig.firstWithdrawalAmount),
        ),
      );
      expect(players.first.canSteal, isTrue);
      final adCounts = players.map((player) => player.adsWatched).toList();
      expect(adCounts, [...adCounts]..sort((a, b) => b.compareTo(a)));
      expect(
        players.take(3).every((player) => player.adsWatched > 100),
        isTrue,
      );
      expect(
        players
            .skip(3)
            .every(
              (player) => player.adsWatched >= 30 && player.adsWatched <= 98,
            ),
        isTrue,
      );
      for (var start = 0; start < 50; start += 10) {
        final group = players.skip(start).take(10);
        expect(group.where((player) => player.canSteal), hasLength(6));
      }
      expect(players.skip(50).where((player) => player.canSteal), hasLength(3));
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is TPImg &&
              widget.name == 'assets/image/home/tp_home_avatar_badge.png',
        ),
        findsNothing,
      );

      for (final player in players.take(3)) {
        expect(find.text(player.username, findRichText: true), findsOneWidget);
        final avatar = find.byWidgetPredicate(
          (widget) => widget is TPImg && widget.name == player.avatarAsset,
        );
        expect(tester.getSize(avatar), const Size(48, 48));
      }

      for (final player in [
        players.first,
        players.firstWhere((p) => !p.canSteal),
      ]) {
        final name = find.text(player.username, findRichText: true);
        await tester.scrollUntilVisible(name, 100);
        final earnings = TPPaymentConfig.money(player.totalEarning);
        final card = find.ancestor(of: name, matching: find.byType(InkWell));
        final marker = find.byKey(ValueKey('tp-rank-steal-${player.username}'));
        final reward = find.byKey(
          ValueKey('tp-rank-reward-${player.username}'),
        );
        expect(marker, player.canSteal ? findsOneWidget : findsNothing);
        expect(reward, player.canSteal ? findsOneWidget : findsNothing);
        if (player.canSteal) {
          final opacity = find.descendant(
            of: marker,
            matching: find.byType(Opacity),
          );
          final positions = <Offset>{};
          var fadedOut = false;
          for (var frame = 0; frame < 13; frame++) {
            await tester.pump(const Duration(milliseconds: 200));
            final alpha = tester.widget<Opacity>(opacity).opacity;
            fadedOut |= alpha == 0;
            if (alpha > .5) {
              positions.add(
                tester.getCenter(
                  find.descendant(of: marker, matching: find.byType(TPImg)),
                ),
              );
            }
          }
          expect(fadedOut, isTrue);
          expect(positions, hasLength(greaterThan(1)));
        }
        expect(
          find.descendant(
            of: card,
            matching: find.text('Total earning: $earnings', findRichText: true),
          ),
          findsOneWidget,
        );
        final displayed = player.canSteal
            ? tester.widget<TPText>(reward).text
            : null;

        await tester.tap(name);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
        final details = find.byType(TPRankedPlayerDialog);
        if (!player.canSteal) {
          expect(details, findsNothing);
          continue;
        }
        final dialog = tester.widget<TPRankedPlayerDialog>(details);
        expect(dialog.player?.id, player.id);
        expect(TPPaymentConfig.money(dialog.rewardDollars!), displayed);
        expect(
          find.text('Ads Watched : ${player.adsWatched}', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('Total Earnings : $earnings', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: details,
            matching: find.text(earnings, findRichText: true),
          ),
          findsNothing,
        );
        expect(dialog.bulletinAmounts, hasLength(3));
        for (final (index, amount) in dialog.bulletinAmounts.indexed) {
          expect(TPPaymentConfig.withdrawalAmounts, contains(amount));
          final row = find.byKey(
            ValueKey('tp-ranked-apple-bulletin-${index + 1}'),
          );
          expect(
            find.descendant(
              of: row,
              matching: find.text(
                '${player.username}  got 10 right and earned ${TPPaymentConfig.money(amount, decimals: 0)}!',
                findRichText: true,
              ),
            ),
            findsOneWidget,
          );
        }
        expect(
          find.descendant(
            of: details,
            matching: find.widgetWithText(TPDialogButton, 'Swipe Cash'),
          ),
          findsOneWidget,
        );
        await tester.tapAt(const Offset(5, 5));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(details, findsNothing);
      }

      final lastName = find.text(players.last.username, findRichText: true);
      await tester.scrollUntilVisible(lastName, 455);
      expect(lastName.hitTestable(), findsOneWidget);
      expect(find.text('56', findRichText: true), findsOneWidget);
      expect(find.text('57', findRichText: true), findsNothing);
      final lastAvatar = find.byWidgetPredicate(
        (widget) => widget is TPImg && widget.name == players.last.avatarAsset,
      );
      expect(tester.getSize(lastAvatar), const Size(40, 40));
    },
  );

  testWidgets('A spent slot only refills during foreground time', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final players = await TPUserDataManager.getPSUserData();
    final player = players
        .skip(3)
        .take(7)
        .firstWhere((entry) => entry.canSteal);
    final schedule = await TPRankStealSchedule.load(players);
    expect(schedule.use(player), isTrue);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TPHomePage())),
    );
    await tester.pump();
    final name = find.text(player.username, findRichText: true);
    final marker = find.byKey(ValueKey('tp-rank-steal-${player.username}'));
    await tester.scrollUntilVisible(name, 70);
    expect(marker, findsNothing);

    final group = players.take(10);
    final spent = await TPRankStealSchedule.load(players);
    expect(group.where(spent.canSteal), hasLength(5));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 8));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(minutes: 4));
    final stillWaiting = await TPRankStealSchedule.load(players);
    expect(group.where(stillWaiting.canSteal), hasLength(5));
    await tester.pump(const Duration(minutes: 3, seconds: 1));
    final refilled = await TPRankStealSchedule.load(players);
    expect(group.where(refilled.canSteal), hasLength(6));
    expect(
      group.where(refilled.canSteal).any((entry) => !entry.canSteal),
      isTrue,
    );
    expect(refilled.canSteal(players.first), isTrue);
  });

  test(
    'Top ranked player keeps its slot and rotates another after cooldown',
    () async {
      final players = await TPUserDataManager.getPSUserData();
      final group = players.take(10);
      final schedule = await TPRankStealSchedule.load(players);
      final initial = group.where(schedule.canSteal).toSet();
      expect(schedule.use(players.first), isTrue);
      expect(schedule.canSteal(players.first), isTrue);
      schedule.advance(299);
      expect(group.where(schedule.canSteal).toSet(), initial);
      schedule.checkpoint();

      final restored = await TPRankStealSchedule.load(players);
      restored.advance(121);
      final refreshed = group.where(restored.canSteal).toSet();
      expect(refreshed, hasLength(6));
      expect(refreshed.difference(initial), hasLength(1));
      expect(restored.canSteal(players.first), isTrue);
    },
  );

  testWidgets('Rank details show the tree for the selected earnings tier', (
    tester,
  ) async {
    for (final (earnings, stage) in [
      (98.99, TPHomeStage.cash),
      (99.0, TPHomeStage.redApple),
      (99.99, TPHomeStage.redApple),
      (100.0, TPHomeStage.goldApple),
      (100.01, TPHomeStage.goldApple),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: TPRankedPlayerDialog(
            player: TPUserData(
              id: 1,
              username: 'Player_abc123',
              totalEarning: earnings,
              adsWatched: 20,
            ),
            onPressed: () {},
          ),
        ),
      );
      final tree = find.byType(TPHomeTree);
      expect(tester.widget<TPHomeTree>(tree).stage, stage, reason: '$earnings');
      if (stage == TPHomeStage.cash) {
        final sway = find.descendant(
          of: tree,
          matching: find.byType(Transform),
        );
        final initial = tester.widget<Transform>(sway).transform;
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.widget<Transform>(sway).transform, isNot(initial));
      }
    }
  });

  testWidgets(
    'Rank refreshes at local midnight and after a day in background',
    (tester) async {
      var now = DateTime(2026, 12, 9, 23, 59, 59);
      final snapshots = <List<TPUserData>>[];
      final refresher = TPDailyRankRefresher(
        now: () => now,
        onRefresh: () async {
          snapshots.add(await TPUserDataManager.getPSUserData(now: now));
        },
      );

      refresher.start();
      try {
        await tester.pump();
        expect(snapshots, hasLength(1));
        final first = snapshots.single;
        final sameDay = await TPUserDataManager.getPSUserData(now: now);
        expect(
          sameDay.map((player) => player.toJson()),
          first.map((p) => p.toJson()),
        );

        now = now.add(const Duration(milliseconds: 999));
        await tester.pump(const Duration(milliseconds: 999));
        expect(snapshots, hasLength(1));

        now = now.add(const Duration(milliseconds: 1));
        await tester.pump(const Duration(milliseconds: 1));
        expect(now, DateTime(2026, 12, 10));
        expect(snapshots, hasLength(2));
        expect(
          snapshots.last.map((player) => player.username),
          isNot(first.map((player) => player.username)),
        );

        refresher.didChangeAppLifecycleState(AppLifecycleState.paused);
        now = DateTime(2026, 12, 11, 8);
        await tester.pump();
        expect(snapshots, hasLength(2));
        refresher.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump();
        expect(snapshots, hasLength(3));
        expect(snapshots, everyElement(hasLength(56)));
      } finally {
        refresher.dispose();
      }
    },
  );
}
