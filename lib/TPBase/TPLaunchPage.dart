import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../TPGuide/TPOnboardingManager.dart';
import '../TPTool/TPAdManger.dart';
import '../TPTool/TPImg.dart';
import '../TPTool/TPInitSdk.dart';
import '../TPTool/TPInstallPlayerId.dart';
import '../TPTool/TPLocalProvider.dart';
import '../TPTool/TPLogger.dart';
import '../TPTool/TPText.dart';
import 'TPLaunchArtwork.dart';
import 'TPLaunchController.dart';

class TPLaunchPage extends StatefulWidget {
  const TPLaunchPage({super.key, required this.onCompleted});

  final VoidCallback onCompleted;

  @override
  State<TPLaunchPage> createState() => _TPLaunchPageState();
}

class _TPLaunchPageState extends State<TPLaunchPage>
    with SingleTickerProviderStateMixin {
  static const _designWidth = 375.0;
  static const _designHeight = 812.0;

  late final TPLaunchController _progress;
  bool _onboardingCompleted = false;
  bool _launchCompleted = false;

  @override
  void initState() {
    super.initState();
    _progress = TPLaunchController(vsync: this)
      ..addStatusListener(_onProgressStatus);
    unawaited(_startLoading());
  }

  Future<void> _startLoading() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      TPLocalProvider.instance.restoreDollarBalance(preferences);
      TPLocalProvider.instance.restoreTreeLevel(preferences);
      _onboardingCompleted = TPOnboardingManager.hasCompleted(preferences);
      await TPInstallPlayerId.load();
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to restore launch state',
        error: error,
        stackTrace: stackTrace,
      );
    }

    if (!mounted) return;
    _progress.forward();
    unawaited(
      TPSDKHelpers().initSDK(preloadLaunchInterstitial: _onboardingCompleted),
    );
  }

  void _onProgressStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) unawaited(_finishCountdown());
  }

  Future<void> _finishCountdown() async {
    if (!_onboardingCompleted) {
      _completeLaunch();
      return;
    }

    try {
      await TPPigAds().tp_showAd(
        context,
        TPPigAds.interstitialPlacementId,
        mustShow: true,
        showDialog: false,
        onCacheResponse: (available) {
          if (!available) _completeLaunch();
        },
        adDidClosed: (_) => _completeLaunch(),
      );
    } catch (error, stackTrace) {
      ASLogger.instance.error(
        'Unable to show the cold-start interstitial',
        error: error,
        stackTrace: stackTrace,
      );
      _completeLaunch();
    }
  }

  void _completeLaunch() {
    if (!mounted || _launchCompleted) return;
    _launchCompleted = true;
    widget.onCompleted();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Scaffold(
      backgroundColor: const Color(0xFF104118),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const TPImg(
            name: 'assets/image/tp_launch_background.png',
            fit: BoxFit.cover,
          ),
          SafeArea(
            top: false,
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final height = constraints.maxHeight;
                final scale = math.min(
                  1.35,
                  math.min(width / _designWidth, height / _designHeight),
                );
                if (scale <= 0) return const SizedBox.shrink();
                final letterbox = (height - _designHeight * scale) / 2;
                final controlsLift = math.max(
                  0.0,
                  bottomInset - letterbox - 34 * scale,
                );
                final loadingLabelWidth = math.min(
                  width,
                  math.max(136.0, 120 * scale),
                );

                return Stack(
                  children: [
                    Center(
                      child: SizedBox(
                        width: _designWidth * scale,
                        height: _designHeight * scale,
                        child: const FittedBox(
                          child: SizedBox(
                            width: _designWidth,
                            height: _designHeight,
                            child: IgnorePointer(child: TPLaunchArtwork()),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: letterbox + 660 * scale - controlsLift,
                      left: (width - 299 * scale) / 2,
                      width: 300 * scale,
                      child: AnimatedBuilder(
                        animation: _progress,
                        builder: (context, child) => LinearProgressIndicator(
                          value: _progress.value,
                          minHeight: math.max(5, 7 * scale),
                          backgroundColor: const Color(0xFF0C300D),
                          color: const Color(0xFF1EFF00),
                          borderRadius: BorderRadius.circular(4),
                          trackGap: 0,
                          stopIndicatorRadius: 0,
                          semanticsLabel: 'Loading',
                        ),
                      ),
                    ),
                    Positioned(
                      top: letterbox + 682 * scale - controlsLift,
                      left: (width - loadingLabelWidth) / 2 + 5 * scale,
                      width: loadingLabelWidth,
                      height: math.max(16, 18 * scale),
                      child: AnimatedBuilder(
                        animation: _progress,
                        builder: (context, child) => TPText(
                          key: const ValueKey('tp-launch-loading-label'),
                          text:
                              'Loading... ${(_progress.value * 100).floor()}%',
                          size: math.max(13, 15 * scale),
                          color: Colors.white,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
