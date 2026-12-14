import 'package:cloudx_flutter/cloudx.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPDialog/TPAccountDialogs.dart';
import 'package:treeperks/TPDialog/TPDialogWidgets.dart';
import 'package:treeperks/TPModel/TPFkModel.dart';
import 'package:treeperks/TPTool/TPAdManger.dart';
import 'package:treeperks/TPTool/TPFKManger.dart';

const _connectivity = MethodChannel('dev.fluttercommunity.plus/connectivity');
const _cloudX = MethodChannel('cloudx_flutter_sdk');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'An ad request without inventory distinguishes offline and online',
    (tester) async {
      var connectivity = 'none';
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        _connectivity,
        (_) async => connectivity,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(_connectivity, null),
      );
      final context = await _mount(tester);
      final ads = TPPigAds();

      expect(await _requestWithoutAd(context), TPAccountDialogKind.network);
      expect(find.byType(TPAccountDialog), findsNothing);
      final problem = ads.showProblem(context, TPAccountDialogKind.network);
      final duplicate = ads.showProblem(context, TPAccountDialogKind.network);
      await tester.pumpAndSettle();
      expect(find.byType(TPAccountDialog), findsOneWidget);
      expect(await duplicate, isNull);
      await tester.tap(find.byType(TPDialogCloseButton));
      await tester.pumpAndSettle();
      expect(await problem, isNull);

      connectivity = 'ethernet';
      expect(
        await _requestWithoutAd(context),
        TPAccountDialogKind.adUnavailable,
      );
    },
  );

  testWidgets(
    'The configured cap applies at equality and resets on a new day',
    (tester) async {
      final risk = TPFKManger();
      final previous = risk.fkModel;
      addTearDown(() => risk.fkModel = previous);
      risk.fkModel = TPFkModel()
        ..ui.behavior = 1
        ..behavior.wrong_deem_ad_more = 90
        ..behavior.ad_daily_show = 5;
      final now = DateTime.now();
      final today = DateUtils.dateOnly(now).toIso8601String();
      final yesterday = DateTime(
        now.year,
        now.month,
        now.day - 1,
      ).toIso8601String();
      final preferences = await SharedPreferences.getInstance();
      await preferences.setInt('tp_ad_show_index', 50);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_connectivity, (_) async => 'wifi');
      addTearDown(
        () => messenger.setMockMethodCallHandler(_connectivity, null),
      );
      final context = await _mount(tester);

      expect(
        await _requestWithoutAd(context),
        TPAccountDialogKind.adUnavailable,
      );
      await preferences.setStringList('tp_ad_daily_impressions', [today, '5']);
      expect(await _requestWithoutAd(context), TPAccountDialogKind.adLimit);
      await preferences.setStringList('tp_ad_daily_impressions', [
        yesterday,
        '5',
      ]);
      expect(
        await _requestWithoutAd(context),
        TPAccountDialogKind.adUnavailable,
      );

      await preferences.setBool('tp_fk_number_status', true);
      expect(await _requestWithoutAd(context), TPAccountDialogKind.adLimit);
    },
  );

  testWidgets(
    'SDK display failure reports the problem before closing with false',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_connectivity, (_) async => 'none');
      messenger.setMockMethodCallHandler(_cloudX, (call) async {
        return switch (call.method) {
          'isInitialized' || 'isRewardedReady' => true,
          _ => null,
        };
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(_connectivity, null);
        messenger.setMockMethodCallHandler(_cloudX, null);
      });
      final context = await _mount(tester);
      final ads = TPPigAds();
      await CloudX.initialize(appKey: 'test');
      ads.preloadForLaunch('cloudx', interstitial: false);
      final unitId = ads.psPigAdModel!.rv
          .firstWhere((unit) => unit.platform == 'cloudx')
          .unitId;
      Future<void> send(String event) async {
        await messenger.handlePlatformMessage(
          _cloudX.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('OnRewarded${event}Event', {
              'adUnitId': unitId,
              'ad': {
                'adUnitId': unitId,
                'adFormat': 'rewarded',
                'networkName': 'mock',
                'revenue': .01,
              },
              'reward': {'label': 'reward', 'amount': 1},
            }),
          ),
          (_) {},
        );
        await tester.pump();
      }

      await send('Loaded');
      final events = <Object>[];
      await ads.tp_showAd(
        context,
        TPPigAds.rewardedPlacementId,
        showDialog: false,
        onCacheResponse: events.add,
        onProblem: events.add,
        adDidClosed: events.add,
      );
      expect(events, isEmpty);
      await send('DisplayFailed');
      await send('Hidden');
      expect(events, [TPAccountDialogKind.network, false]);
    },
  );
}

Future<BuildContext> _mount(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: Scaffold()));
  return tester.element(find.byType(Scaffold));
}

Future<TPAccountDialogKind> _requestWithoutAd(BuildContext context) async {
  final events = <Object>[];
  await TPPigAds().tp_showAd(
    context,
    TPPigAds.rewardedPlacementId,
    showDialog: false,
    onCacheResponse: events.add,
    onProblem: events.add,
    adDidClosed: events.add,
  );
  expect(events, [isA<TPAccountDialogKind>(), false]);
  return events.first as TPAccountDialogKind;
}
