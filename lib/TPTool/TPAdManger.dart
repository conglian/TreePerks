import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:adjust_sdk/adjust.dart';
import 'package:adjust_sdk/adjust_ad_revenue.dart';
import 'package:cloudx_flutter/cloudx.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:treeperks/TPTool/TPLocalProvider.dart';
import 'package:treeperks/TPTool/TPInitSdk.dart';
import 'package:thinkup_sdk/at_interstitial.dart';
import 'package:thinkup_sdk/at_interstitial_response.dart';
import 'package:thinkup_sdk/at_listener.dart';
import 'package:thinkup_sdk/at_rewarded.dart';
import 'package:thinkup_sdk/at_rewarded_response.dart';
import '../TPDialog/TPAccountDialogs.dart';
import '../TPDialog/TPDialogs.dart';
import '../TPModel/TPAdModel.dart';
import 'TPFKManger.dart';
import 'TPGameProgress.dart';
import 'TPLogger.dart';
import 'TPTBAEventTool.dart';

Map<String, dynamic> tp_defaultAdConfig = {
  "iv": [
    {
      "unitId": "n1hqnb4dvjkq8b",
      "platform": "topon",
      "adtype": "interstitial",
      "ctime": 3000,
      "weight": 3,
    },
    {
      "unitId": "nyr8CPqDRNZRcZmZeBVIK",
      "platform": "cloudx",
      "adtype": "interstitial",
      "ctime": 3000,
      "weight": 3,
    },
  ],
  "rv": [
    {
      "unitId": "n1hqnb4dvsjg3n",
      "platform": "topon",
      "adtype": "reward",
      "ctime": 3000,
      "weight": 3,
    },
    {
      "unitId": "FGPueNGqaa88h1fp-_-Y4",
      "platform": "cloudx",
      "adtype": "reward",
      "ctime": 3000,
      "weight": 3,
    },
  ],
};

class TPPigAdModel {
  String type;
  String source;

  double ecpm;
  String ad_identifer;
  int status;
  String networkName;
  String sdk;

  TPPigAdModel({
    required this.type,
    required this.source,
    required this.ecpm,
    required this.ad_identifer,
    required this.status,
    required this.networkName,
    required this.sdk,
  });

  String getTypeToServer() {
    if (type == "reward") {
      return "rv";
    } else {
      return "int";
    }
  }
}

class TPPigAds {
  /// 广告位名称末尾使用 `_rv` 表示激励广告。
  static const rewardedPlacementId = '_rv';

  /// 广告位名称末尾使用 `_int` 表示插屏广告。
  static const interstitialPlacementId = '_int';
  static const _dailyImpressionsKey = 'tp_ad_daily_impressions';

  static final TPPigAds _instance = TPPigAds._internal();

  factory TPPigAds() {
    return _instance;
  }

  TPPigAds._internal();

  TPAdModel? _TPPigAdModel;

  TPAdModel? psPigAdModel = TPAdModel.fromJson(tp_defaultAdConfig);

  bool _pigAdDelegateCreated = false;

  bool init_suc = false;

  String? quizAdPlaceID;

  Function(bool)? onAdClosed;
  Future<void> Function()? _onDisplayFailed;
  bool _preparingAd = false;
  bool _showingProblem = false;
  bool _countedActiveImpression = false;
  // 保存上次播放广告时间
  DateTime? _savedTime = DateTime.now();

  DateTime int_start = DateTime.now();

  DateTime read_start = DateTime.now();

  int _adShowed = 0;
  int _adClicked = 0;
  int adShowedToday = 0;
  double _adRevenues = 0.0;

  List<TPPigAdModel> _ads = [];
  // 是否显示广告中
  late bool is_showAd = false;
  // 测试打开，上线关闭
  final bool skipAd = true;

  /// 在聚合 SDK 就绪后预加载冷启动插屏或新手流程的首个激励广告。
  void preloadForLaunch(String source, {required bool interstitial}) {
    final config = _TPPigAdModel ?? psPigAdModel;
    if (config == null) return;
    final adType = interstitial ? 'interstitial' : 'reward';
    final units = (interstitial ? config.iv : config.rv).where(
      (unit) => unit.platform == source &&
          !_ads.any((ad) => ad.ad_identifer == unit.unitId),
    );
    addAds(units.toList());
    if (!_pigAdDelegateCreated && _ads.isNotEmpty) _createListener();
    _requestAd(
      defaultIndex: [
        for (var i = 0; i < _ads.length; i++)
          if (_ads[i].source == source && _ads[i].type == adType) i,
      ],
    );
  }

  Future<void> init({TPAdModel? inputAd}) async {
    _ads = [];
    ASLogger.instance.debug(
      "$runtimeType init ad json,remote value is $inputAd",
    );
    try {
      await setAdConfigData(inputAdModel: inputAd ?? psPigAdModel);
      _getCacheData();

      if (!_prepareRequest()) {
        return;
      }
      _requestAd();
    } catch (error) {
      ASLogger.instance.debug("$runtimeType init ad error $error");
    }
  }

  void addAds(List<TPAdUnitModel> list) {
    for (final d in list) {
      if (d.platform != "topon" && d.platform != "cloudx") {
        continue;
      }
      _ads.add(
        TPPigAdModel(
          type: d.adType,
          source: d.platform,
          ecpm: 0,
          ad_identifer: d.unitId,
          status: 0,
          networkName: "",
          sdk: "",
        ),
      );
    }
  }

  void _getCacheData() {
    _adShowed = TPLocalProvider.instance.tp_ad_show_number;
    _adClicked = 0;
    adShowedToday = 0;
    _adRevenues = 0;
  }

  /// 统一播放入口。激励只查激励库存，插屏先按当前本地美元余额判断概率。
  /// 广告位可以直接使用 `_rv`、`_int`，也可以在后缀前加场景名。
  /// `mustShow` 让冷启动等有明确展示规则的场景直接检查插屏库存。
  /// `adDidClosed` 在 SDK 报告关闭时返回 true，调用方可以发放本地奖励。
  /// 展示失败时返回 false。`onProblem` 可将弹窗交给有独立领奖弹窗的调用方。
  Future<void> tp_showAd(
    BuildContext context,
    String placeID, {
    required Function(bool) onCacheResponse,
    required Function(bool) adDidClosed,
    bool mustShow = false,
    bool showDialog = true,
    void Function(TPAccountDialogKind)? onProblem,
  }) async {
    if (skipAd) {
      adDidClosed.call(true);
      resetHandler();
      return;
    }
    final adType = switch (placeID) {
      final id when id.endsWith(rewardedPlacementId) => 'reward',
      final id when id.endsWith(interstitialPlacementId) => 'interstitial',
      _ => null,
    };
    if (adType == null) {
      ASLogger.instance.warning('Invalid ad placement: $placeID');
      onCacheResponse(false);
      return;
    }
    if (_preparingAd ||
        _showingProblem ||
        onAdClosed != null ||
        someAdIsShowing()) {
      onCacheResponse(false);
      return;
    }

    Future<void> reportProblem([TPAccountDialogKind? kind]) async {
      if (!showDialog && onProblem == null) return;
      final problem = kind ?? await _classifyUnavailableAd();
      onProblem?.call(problem);
      if (showDialog && context.mounted) {
        unawaited(showProblem(context, problem));
      }
    }

    _preparingAd = true;
    try {
      if (adType == 'interstitial' && !mustShow) {
        final TPGameProgress config;
        try {
          config = await TPGameProgress.load();
        } catch (error) {
          ASLogger.instance.warning(
            'Unable to read interstitial probability: $error',
          );
          onCacheResponse(false);
          return;
        }
        if (!config.shouldShowInterstitial(
          TPLocalProvider.instance.tp_dolas_number,
        )) {
          onCacheResponse(false);
          return;
        }
      }

      final risk = TPFKManger();
      final limit = risk.fkModel.behavior.ad_daily_show;
      if (risk.fkModel.ui.behavior == 1 &&
          limit > 0 &&
          await _dailyImpressions() >= limit) {
        await reportProblem(TPAccountDialogKind.adLimit);
        onCacheResponse(false);
        return;
      }
      if (await risk.tp_checkAllStatus()) {
        ASLogger.instance.debug('风控不发起广告显示');
        tp_event_fire('tp_fk_un', {});
        await reportProblem(TPAccountDialogKind.adLimit);
        onCacheResponse(false);
        return;
      }
      if (!context.mounted) {
        onCacheResponse(false);
        return;
      }
      onAdClosed = adDidClosed;
      _onDisplayFailed = reportProblem;
      quizAdPlaceID = placeID;
      tp_event_fire('nskdh_ad_chance', {"ad_pos_id": placeID});

      await _showCachedAd(adType, placeID, onCacheResponse, context);
    } finally {
      _preparingAd = false;
    }
  }

  Future<void> _showCachedAd(
    String adType,
    String placeID,
    Function(bool) onCacheResponse,
    BuildContext context,
  ) async {
    for (final index in _cachedAdIndices(adType)) {
      final ad = _ads[index];

      ASLogger.instance.debug(
        "$runtimeType prepare to show ad,type=$adType, id=${ad.ad_identifer}",
      );

      try {
        if (await _tryShowAd(ad, placeID, context)) return;
      } catch (error) {
        ASLogger.instance.warning('Unable to show ad $placeID: $error');
      }

      is_showAd = false;
      ad.status = 0;
    }
    ASLogger.instance.debug(
      "$runtimeType prepare to show ad,type=$adType but no caches find!!",
    );
    tp_event_fire("nskdh_ad_impression_fail", {
      "ad_pos_id": placeID,
      "reason": 'notPrepared',
    });

    try {
      await _onDisplayFailed?.call();
    } finally {
      resetHandler();
    }
    final notRequestingAd = _findNotRequestingAds(adType);
    if (notRequestingAd.isNotEmpty) {
      _requestAd(defaultIndex: notRequestingAd);
    }
    onCacheResponse(false);
  }

  List<int> _cachedAdIndices(String adType) => [
    for (var i = 0; i < _ads.length; i++)
      if (_ads[i].status == 1 && _ads[i].type == adType) i,
  ]..sort((a, b) => _ads[b].ecpm.compareTo(_ads[a].ecpm));

  List<int> _findNotRequestingAds(String adType) {
    final result = <int>[];
    for (int i = 0; i < _ads.length; i++) {
      if (_ads[i].status == 0 && _ads[i].type == adType) {
        result.add(i);
      }
    }
    return result;
  }

  Future<bool> _tryShowAd(
    TPPigAdModel ad,
    String placeID,
    BuildContext context,
  ) async {
    final id = ad.ad_identifer;
    final isCloudX = ad.source == 'cloudx';
    final isRewarded = ad.type == 'reward';
    final readiness = switch ((isCloudX, isRewarded)) {
      (true, true) => CloudX.isRewardedReady(adUnitId: id),
      (true, false) => CloudX.isInterstitialReady(adUnitId: id),
      (false, true) => ATRewardedManager.rewardedVideoReady(placementID: id),
      (false, false) => ATInterstitialManager.hasInterstitialAdReady(
        placementID: id,
      ),
    };
    final ready = await readiness.timeout(
      const Duration(seconds: 1),
      onTimeout: () => false,
    );
    if (!ready || !context.mounted) {
      tp_event_fire("nskdh_ad_impression_fail", {
        "ad_pos_id": placeID,
        "reason": 'notPrepared',
      });
      return false;
    }

    is_showAd = true;
    ad.status = 2;
    if (isCloudX) {
      if (isRewarded) {
        CloudX.showRewarded(adUnitId: id);
      } else {
        CloudX.showInterstitial(adUnitId: id, placement: placeID);
      }
    } else {
      // TopOn Android 通过事件报告播放结果，展示方法本身可能不会返回。
      final closeCallback = onAdClosed;
      final request = isRewarded
          ? ATRewardedManager.showRewardedVideo(placementID: id)
          : ATInterstitialManager.showInterstitialAd(placementID: id);
      unawaited(
        request.then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) async {
            if (ad.status == 2 &&
                quizAdPlaceID == placeID &&
                identical(onAdClosed, closeCallback)) {
              await _adDidDisplayedError(id, error.toString());
            }
          },
        ),
      );
    }
    return true;
  }

  void adImpression(Map extMap) async {
    ASLogger.instance.debug('extMap1=$extMap');
    final ecpms = _parseAdRevenue(extMap['publisher_revenue']) ?? 0.0;
    String adunit_format = extMap['adunit_format'] ?? '';
    tp_ad_fire({
      "strange": ecpms * 1000000,
      "shiv": (extMap["network_name"] as String?)?.toLowerCase(),
      "pothole": 'topon_sdk',
      "pharmacy": extMap['adunit_id'],
      "lenin": quizAdPlaceID,
      "buckskin": adunit_format.contains('Rewarded') ? 'rv' : 'int',
    });
    adRevenues(ecpms);
    // to sdk
    AdjustAdRevenue adjustAdRevenue = AdjustAdRevenue('topon_sdk');
    adjustAdRevenue.adRevenueNetwork = extMap["network_name"];
    adjustAdRevenue.setRevenue(ecpms, "USD");
    adjustAdRevenue.adRevenuePlacement = quizAdPlaceID;
    adjustAdRevenue.adRevenueUnit = extMap['adunit_id'];
    Adjust.trackAdRevenue(adjustAdRevenue);
    TPFacebookAnalytics.logPurchase(ecpms, "USD");
  }

  void adImpressionClondx(CloudXAd cloudxAd) async {
    double ecpms = cloudxAd.revenue;
    String adunit_format = cloudxAd.adFormat.value;
    ASLogger.instance.debug('adunit_format=$adunit_format');
    tp_ad_fire({
      "strange": ecpms * 1000000,
      "shiv": cloudxAd.networkName.toLowerCase(),
      "pothole": 'cloudx_sdk',
      "pharmacy": cloudxAd.adUnitId,
      "lenin": quizAdPlaceID,
      "buckskin": adunit_format.contains('rewarded') ? 'rv' : 'int',
    });
    adRevenues(ecpms);
    // to sdk
    AdjustAdRevenue adjustAdRevenue = AdjustAdRevenue('publisher_sdk');
    adjustAdRevenue.adRevenueNetwork = cloudxAd.networkName;
    adjustAdRevenue.setRevenue(ecpms, "USD");
    adjustAdRevenue.adRevenuePlacement = quizAdPlaceID;
    adjustAdRevenue.adRevenueUnit = cloudxAd.adUnitId;
    Adjust.trackAdRevenue(adjustAdRevenue);
    TPFacebookAnalytics.logPurchase(ecpms, "USD");
  }

  /// 显示同一个广告错误弹窗一次。返回 true 表示点了主按钮。
  Future<bool?> showProblem(
    BuildContext context,
    TPAccountDialogKind kind,
  ) async {
    if (!context.mounted ||
        _showingProblem ||
        ModalRoute.isCurrentOf(context) == false) {
      return null;
    }
    _showingProblem = true;
    try {
      return await TPDialogs.showAccountNoticeAction(context, kind);
    } catch (error) {
      ASLogger.instance.warning('Unable to display the ad notice: $error');
      return null;
    } finally {
      _showingProblem = false;
    }
  }

  Future<TPAccountDialogKind> _classifyUnavailableAd() async {
    try {
      final connected = await TPNetworkUtils.isConnected().timeout(
        const Duration(seconds: 1),
      );
      if (!connected) return TPAccountDialogKind.network;
    } catch (error) {
      ASLogger.instance.warning('Unable to check ad connectivity: $error');
    }
    return TPAccountDialogKind.adUnavailable;
  }

  /// 本地自然日内成功展示过的广告数，与累计展示次数分开记录。
  Future<int> _dailyImpressions({bool increment = false}) async {
    try {
      final today = DateUtils.dateOnly(DateTime.now()).toIso8601String();
      final preferences = await SharedPreferences.getInstance();
      final count = switch (preferences.getStringList(_dailyImpressionsKey)) {
        [final day, final value] when day == today => max(
          0,
          int.tryParse(value) ?? 0,
        ),
        _ => 0,
      };
      if (!increment) return count;
      final updated = count + 1;
      if (!await preferences.setStringList(_dailyImpressionsKey, [
        today,
        updated.toString(),
      ])) {
        ASLogger.instance.warning('Unable to save the daily ad impression');
      }
      return updated;
    } catch (error) {
      ASLogger.instance.warning(
        'Unable to read the daily ad impressions: $error',
      );
      return 0;
    }
  }

  void adShowed() async {
    _adShowed += 1;

    ASLogger.instance.debug("$runtimeType ad show times $_adShowed");
    await TPLocalProvider.instance.updateint(
      TPLocalProvider.instance.tp_ad_show_numberName,
      TPLocalProvider.instance.tp_ad_show_number + 1,
    );
    await TPLocalProvider.instance.updateint(
      TPLocalProvider.instance.tp_ad_all_numberName,
      TPLocalProvider.instance.tp_ad_all_number + 1,
    );
    if (TPLocalProvider.instance.tp_ad_show_number % 5 == 0 &&
        TPLocalProvider.instance.tp_ad_show_number > 0) {
      tp_event_fire("cash_ad_detail", {
        "ad_from": TPLocalProvider.instance.tp_ad_show_number ?? "",
      });
    }

    update();
  }

  void adClicked() async {
    _adClicked += 1;

    update();
  }

  int getAdShowCount() {
    return _adShowed;
  }

  void adRevenues(double revenue) {
    _adRevenues += revenue;
    update();
  }

  update() async {}
}

extension TPAdServiceExtension on TPPigAds {
  Future<void> setAdConfigData({TPAdModel? inputAdModel}) async {
    _TPPigAdModel = inputAdModel;
  }

  void _requestAd({List<int>? defaultIndex}) {
    for (int i = 0; i < _ads.length; i++) {
      if (defaultIndex != null && !defaultIndex.contains(i)) {
        continue;
      }
      final ad = _ads[i];
      if (ad.status != 0) continue;
      ad.status = 3; // 加载中，避免重复请求同一广告位。
      unawaited(_loadAd(ad));
      tp_event_fire("ad_request", {
        "ad_code_id": ad.ad_identifer,
        "ad_format": ad.type,
        "ad_source_client": ad.source,
      });
    }
  }

  Future<void> _loadAd(TPPigAdModel ad) async {
    final id = ad.ad_identifer;
    try {
      if (ad.source == 'cloudx') {
        if (ad.type == 'interstitial') {
          CloudX.loadInterstitial(adUnitId: id);
        } else {
          CloudX.loadRewarded(adUnitId: id);
        }
      } else if (ad.type == 'interstitial') {
        await ATInterstitialManager.loadInterstitialAd(
          placementID: id,
          extraMap: {},
        );
      } else {
        await ATRewardedManager.loadRewardedVideo(
          placementID: id,
          extraMap: {},
        );
      }
    } catch (error) {
      if (ad.status == 3) ad.status = 0;
      ASLogger.instance.warning('Unable to load ad $id: $error');
    }
  }

  bool _prepareRequest() {
    if (_TPPigAdModel == null) {
      ASLogger.instance.debug(
        "$runtimeType request ad start,but ad model empty...",
      );
      return false;
    }

    addAds(_TPPigAdModel!.iv);
    addAds(_TPPigAdModel!.rv);
    if (_ads.isEmpty) {
      ASLogger.instance.debug(
        "$runtimeType request ad start,but datasource model empty...",
      );
      return false;
    }

    if (!_pigAdDelegateCreated) {
      _createListener();
    }
    return true;
  }

  void _createListener() {
    _toponIntListener();
    _toponRvListener();
    _cloudxIntListener();
    _cloudxRvListener();
    _pigAdDelegateCreated = true;
  }

  void _toponIntListener() {
    ATListenerManager.interstitialEventHandler.listen((value) {
      switch (value.interstatus) {
        case InterstitialStatus.interstitialAdFailToLoadAD:
          _adDidLoadFailed(value.placementID, value.requestMessage, 'topon');
          break;
      // interstitial load finish
        case InterstitialStatus.interstitialAdDidFinishLoading:
          _adDidFinishLoad(toponInt: value);
          break;
      // interstitial play start, some AD platforms have this callback.
        case InterstitialStatus.interstitialAdDidStartPlaying:
          break;
      // interstitial play end, some AD platforms have this callback.
        case InterstitialStatus.interstitialAdDidEndPlaying:
          break;
      // interstitial play fail, some AD platforms have this callback.
        case InterstitialStatus.interstitialDidFailToPlayVideo:
          _adDidDisplayedError(value.placementID, value.requestMessage);
          break;
      // interstitial show succeed
        case InterstitialStatus.interstitialDidShowSucceed:
          adImpression(value.extraMap);
          _adDidDisplayed(
            adID: value.placementID,
            ad_network: value.extraMap['network_name'],
          );
          break;
      // interstitial show fail
        case InterstitialStatus.interstitialFailedToShow:
          _adDidDisplayedError(value.placementID, value.requestMessage);
          break;
      // interstitial clicked
        case InterstitialStatus.interstitialAdDidClick:
          adClicked();
          break;
      // Deeplink
        case InterstitialStatus.interstitialAdDidDeepLink:
          break;
      // interstitial closed
        case InterstitialStatus.interstitialAdDidClose:
          _adDidHidden(adId: value.placementID);
          break;
        case InterstitialStatus.interstitialUnknown:
          break;
        case InterstitialStatus.interstitialAdDidMultipleLoaded:
        case InterstitialStatus.interstitialAdDidAdSourceBiddingAttempt:
          break;
        case InterstitialStatus.interstitialAdDidAdSourceBiddingFilled:
          break;
        case InterstitialStatus.interstitialAdDidAdSourceBiddingFail:
          break;
        case InterstitialStatus.interstitialAdDidAdSourceAttempt:
          break;
        case InterstitialStatus.interstitialAdDidAdSourceLoadFilled:
          break;
        case InterstitialStatus.interstitialAdDidAdSourceLoadFail:
          break;
        case InterstitialStatus.interstitialAdDidReward:
          // TODO: Handle this case.
          break;
      }
    });
  }

  void _toponRvListener() async {
    ATListenerManager.rewardedVideoEventHandler.listen((value) {
      switch (value.rewardStatus) {
      // ad load fail
        case RewardedStatus.rewardedVideoDidFailToLoad:
          _adDidLoadFailed(value.placementID, value.requestMessage, 'topon');
          break;
      // ad load finish
        case RewardedStatus.rewardedVideoDidFinishLoading:
          _adDidFinishLoad(toponReward: value);
          break;
      // ad video start play
        case RewardedStatus.rewardedVideoDidStartPlaying:
          adImpression(value.extraMap);
          _adDidDisplayed(
            adID: value.placementID,
            ad_network: value.extraMap['network_name'] as String? ?? '',
          );
          break;
      // ad video start end
        case RewardedStatus.rewardedVideoDidEndPlaying:
          break;
      // ad video fail to play
        case RewardedStatus.rewardedVideoDidFailToPlay:
          _adDidDisplayedError(value.placementID, value.requestMessage);
          break;
      // 本地奖励统一在广告关闭后发放。
        case RewardedStatus.rewardedVideoDidRewardSuccess:
          break;
      // ad video clicked
        case RewardedStatus.rewardedVideoDidClick:
          adClicked();
          break;
      //Deeplink
        case RewardedStatus.rewardedVideoDidDeepLink:
          break;
        case RewardedStatus.rewardedVideoDidClose:
          _adDidHidden(adId: value.placementID);
          break;
        case RewardedStatus.rewardedVideoDidAgainStartPlaying:
          break;
      // ad video again play end(only TT)
        case RewardedStatus.rewardedVideoDidAgainEndPlaying:
          break;
      // ad video again fail to play(only TT)
        case RewardedStatus.rewardedVideoDidAgainFailToPlay:
          break;
      // ad video again rewarded success(only TT)
        case RewardedStatus.rewardedVideoDidAgainRewardSuccess:
          break;
      // ad video again clicked(only TT)
        case RewardedStatus.rewardedVideoDidAgainClick:
        case RewardedStatus.rewardedVideoUnknown:
          break;
        case RewardedStatus.rewardedVideoDidMultipleLoaded:
          break;
        case RewardedStatus.rewardedVideoDidAdSourceBiddingAttempt:
          break;
        case RewardedStatus.rewardedVideoDidAdSourceBiddingFilled:
          break;
        case RewardedStatus.rewardedVideoDidAdSourceBiddingFail:
          break;
        case RewardedStatus.rewardedVideoDidAdSourceAttempt:
          break;
        case RewardedStatus.rewardedVideoDidAdSourceLoadFilled:
          break;
        case RewardedStatus.rewardedVideoDidAdSourceLoadFail:
          break;
      }
    });
  }

  void _cloudxIntListener() {
    CloudX.setInterstitialListener(
      CloudXInterstitialListener(
        onAdLoaded: (ad) {
          _adDidFinishLoad(cloudxAd: ad);
        },
        onAdLoadFailed: (adUnitId, error) {
          _adDidLoadFailed(adUnitId, error.message, 'cloudx');
        },
        onAdDisplayed: (ad) {
          adImpressionClondx(ad);
          _adDidDisplayed(adID: ad.adUnitId, ad_network: ad.networkName);
        },
        onAdDisplayFailed: (ad, error) {
          _adDidDisplayedError(ad.adUnitId, error.message);
        },
        onAdHidden: (ad) {
          _adDidHidden(adId: ad.adUnitId);
        },
        onAdClicked: (ad) {},
        onAdRevenuePaid: (ad) {},
      ),
    );
  }

  void _cloudxRvListener() {
    CloudX.setRewardedListener(
      CloudXRewardedListener(
        onAdLoaded: (ad) {
          _adDidFinishLoad(cloudxAd: ad);
        },
        onAdLoadFailed: (adUnitId, error) {
          _adDidLoadFailed(adUnitId, error.message, 'cloudx');
        },
        onAdDisplayed: (ad) {
          adImpressionClondx(ad);
          _adDidDisplayed(adID: ad.adUnitId, ad_network: ad.networkName);
        },
        onAdDisplayFailed: (ad, error) {
          _adDidDisplayedError(ad.adUnitId, error.message);
        },
        onAdHidden: (ad) {
          _adDidHidden(adId: ad.adUnitId);
        },
        onAdClicked: (ad) {},
        onAdRevenuePaid: (ad) {},
        onAdReceivedReward: (ad, reward) {},
      ),
    );
  }

  void _adDidFinishLoad({
    ATInterstitialResponse? toponInt,
    ATRewardResponse? toponReward,
    CloudXAd? cloudxAd,
  }) {
    final adID =
        cloudxAd?.adUnitId ?? toponInt?.placementID ?? toponReward?.placementID;
    if (adID == null || adID.isEmpty) return;
    final index = _ads.indexWhere((ad) => ad.ad_identifer == adID);
    if (index == -1) {
      ASLogger.instance.debug(
        "$runtimeType ad did loaded but cant find in ads data from id = $adID",
      );
      return;
    }

    final ad = _ads[index];
    if (ad.status == 2) return;
    // 加载回调即标记可用，价格查询不影响启动页的缓存判断。
    ad.status = 1;
    ad.ecpm = cloudxAd?.revenue ??
        _parseAdRevenue(toponInt?.extraMap['publisher_revenue']) ??
        0.0;
    ad.networkName = cloudxAd == null ? 'topon' : 'cloudx';
    ad.sdk = '${ad.networkName}_sdk';
    ASLogger.instance.debug(
      "$runtimeType ad did load success [${ad.source}] type = ${ad.type} id = ${ad.ad_identifer} ecpm = ${ad.ecpm} network = ${ad.networkName}",
    );
    tp_event_fire("nskdh_ad_return", {
      "ad_code_id": ad.ad_identifer,
      "ad_format": ad.getTypeToServer(),
      "ad_source_client": ad.networkName,
      "nskdh_ad_request_time": Random().nextInt(4),
    });
    if (cloudxAd == null) unawaited(_updateToponCacheRevenue(ad));
  }

  Future<void> _updateToponCacheRevenue(TPPigAdModel ad) async {
    final id = ad.ad_identifer;
    try {
      final request = ad.type == 'reward'
          ? ATRewardedManager.getRewardedVideoValidAds(placementID: id)
          : ATInterstitialManager.getInterstitialValidAds(placementID: id);
      final cached = json.decode(
        await request.timeout(const Duration(seconds: 1)),
      );
      if (ad.status == 1 && cached is List && cached.isNotEmpty) {
        final first = cached.first;
        if (first is Map) {
          ad.ecpm = _parseAdRevenue(first['publisher_revenue']) ?? ad.ecpm;
        }
      }
    } catch (error) {
      ASLogger.instance.debug('Unable to read TopOn ad revenue $id: $error');
    }
  }

  double? _parseAdRevenue(Object? value) =>
      value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');

  void _adDidLoadFailed(String adID, String reason, String type) {
    int index = _ads.indexWhere((test) => test.ad_identifer == adID);
    if (index == -1) {
      ASLogger.instance.debug(
        "$runtimeType ad did load failed but cant find in ads data from id = $adID",
      );
      return;
    }
    if (_ads[index].status == 3) _ads[index].status = 0;
    tp_event_fire("nskdh_ad_return_fail", {
      "ad_code_id": quizAdPlaceID ?? "",
      "ad_format": _ads[index].getTypeToServer(),
      "ad_source_client": type,
      "reason": reason,
    });
    // 延迟1s请求下一条避免出现请求频繁报错
    Future.delayed(Duration(seconds: 2), () {
      _requestAd(defaultIndex: [index]);
    });
  }

  Future<void> _adDidDisplayed({
    required String adID,
    required String ad_network,
  }) async {
    // if (TPLocalProvider.instance.tp_bg_music){
    //   TPAudioUtils().pauseBGM();
    // }
    int index = _ads.indexWhere((test) => test.ad_identifer == adID);
    if (index == -1) {
      ASLogger.instance.debug(
        "$runtimeType ad did display but cant find in ads data from id = $adID",
      );
      tp_event_fire('nskdh_ad_show_suc_not_impression', {});
      return;
    }
    final ad = _ads[index];
    if (ad.status != 2 || _countedActiveImpression) return;
    _countedActiveImpression = true;
    await _dailyImpressions(increment: true);
    await TPLocalProvider.instance.updateint(
      TPLocalProvider.instance.tp_ad_show_indexName,
      TPLocalProvider.instance.tp_ad_show_index + 1,
    );
    await TPLocalProvider.instance.updateint(
      TPLocalProvider.instance.tp_ad_all_numberName,
      TPLocalProvider.instance.tp_ad_all_number + 1,
    );
    // 广告显示
    await TPLocalProvider.instance.updateint(
      TPLocalProvider.instance.tp_ad_show_numberName,
      TPLocalProvider.instance.tp_ad_show_number + 1,
    );

    if (ad.getTypeToServer() == "rv") {
      await TPLocalProvider.instance.updateint(
        TPLocalProvider.instance.tp_ad_reawrd_all_numberName,
        TPLocalProvider.instance.tp_ad_reawrd_all_number + 1,
      );
      // 判断两次播放间隔小于30s
      int secondsDiff = DateTime.now().difference(_savedTime!).inSeconds;
      if (secondsDiff < TPFKManger().fkModel.behavior.ad_short_show.duration &&
          _savedTime != null) {
        // 添加次数
        await TPLocalProvider.instance.updateint(
          TPLocalProvider.instance.tp_ad_short_show_numberName,
          TPLocalProvider.instance.tp_ad_short_show_number + 1,
        );
        // 大于等于次数被风控
        ASLogger.instance.debug(
          'TPFKManger().fkModel.behavior.ad_short_show.value=${TPFKManger().fkModel.behavior.ad_short_show.value}',
        );
        ASLogger.instance.debug(
          'WUUserHelpers().wu_ad_short_show_number=${TPLocalProvider.instance.tp_ad_short_show_number}',
        );
        if (TPFKManger().fkModel.behavior.ad_short_show.value <=
            TPLocalProvider.instance.tp_ad_short_show_number) {
          tp_event_fire('risk_chance', {'risk_from': 'ad_short_show'});
          await TPLocalProvider.instance.updateBool(
            TPLocalProvider.instance.tp_fk_ad_short_showName,
            true,
          );
        }
      }
    }

    ASLogger.instance.debug(
      "$runtimeType ad did display success [${ad.source}] type = ${ad.type} id = ${ad.ad_identifer}",
    );

    adShowed();
  }

  void _adDidHidden({required String adId}) {
    // if (TPLocalProvider.instance.tp_bg_music){
    //   TPAudioUtils().playBGM();
    // }
    int index = _ads.indexWhere((test) => test.ad_identifer == adId);
    if (index == -1) {
      ASLogger.instance.debug(
        "$runtimeType ad did hidden but cant find in ads data from id = $adId",
      );
      return;
    }
    final ad = _ads[index];
    if (ad.status != 2) return;
    is_showAd = false;
    _savedTime = DateTime.now();
    ASLogger.instance.debug("$runtimeType ad did hidden success id = $adId");
    ad.status = 0;
    tp_event_fire("nskdh_ad_imp_close", {
      "ad_pos_id": quizAdPlaceID ?? "none",
      "msg": "impsus",
      "ad_format": _ads[index].getTypeToServer(),
      "ad_code_id": _ads[index].ad_identifer,
    });

    final callback = onAdClosed;
    resetHandler();
    try {
      callback?.call(true);
    } finally {
      _requestAd(defaultIndex: [index]);
    }
  }

  Future<void> _adDidDisplayedError(String adID, String errorString) async {
    int index = _ads.indexWhere((test) => test.ad_identifer == adID);

    if (index == -1) {
      ASLogger.instance.debug(
        "$runtimeType ad did display error but cant find in ads data from id = $adID",
      );
      return;
    }
    if (_ads[index].status != 2) return;
    _ads[index].status = 0;
    is_showAd = false;
    ASLogger.instance.debug(
      "$runtimeType ad did display error [${_ads[index].source}] type = ${_ads[index].type} id = ${_ads[index].ad_identifer}",
    );

    tp_event_fire("nskdh_ad_impression_fail", {
      "ad_pos_id": quizAdPlaceID ?? "",
      "reason": errorString,
    });

    final callback = onAdClosed;
    final reportProblem = _onDisplayFailed;
    try {
      await reportProblem?.call();
    } finally {
      resetHandler();
      try {
        callback?.call(false);
      } finally {
        _requestAd(defaultIndex: [index]);
      }
    }
  }

  bool findTag(List<TPAdUnitModel> data, String adID) {
    bool finded = false;
    for (int i = 0; i < data.length; i++) {
      if (data[i].unitId == adID) {
        finded = true;
        break;
      }
    }
    return finded;
  }

  void resetHandler() {
    onAdClosed = null;
    _onDisplayFailed = null;
    _countedActiveImpression = false;
    quizAdPlaceID = null;
  }

  bool someAdIsShowing() {
    return _ads.any((e) => e.status == 2);
  }
}

class TPNetworkUtils {
  /// 检查当前设备是否有可用的网络连接方式。
  static Future<bool> isConnected() async {
    return await Connectivity().checkConnectivity() != ConnectivityResult.none;
  }

  /// 监听网络状态变化
  static Stream<ConnectivityResult> getNetworkChanges() {
    return Connectivity().onConnectivityChanged;
  }
}

