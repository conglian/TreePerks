import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:spine_flutter/spine_flutter.dart';

import '../TPTool/TPImg.dart';
import '../TPTool/TPHomeProgress.dart';
import '../TPTool/TPLocalProvider.dart';
import '../TPTool/TPSpineWidget.dart';

enum _TreeStage {
  cash('assets/image/home/tp_home_tree.png'),
  redApple('assets/image/dialog/account/tp_dialog_account_apple_tree.png'),
  goldApple('assets/image/home/tp_home_gold_tree.png');

  const _TreeStage(this.poster);

  final String poster;

  static _TreeStage forHomeStage(TPHomeStage stage) =>
      switch (stage.treeLevel) {
        0 => cash,
        1 => redApple,
        _ => goldApple,
      };

  Widget buildPoster() => TPImg(name: poster, fit: BoxFit.contain);
}

class TPHomeTree extends StatelessWidget {
  const TPHomeTree({super.key, this.stage});

  /// 指定阶段时用于独立展示，否则随本机首页进度更新。
  final TPHomeStage? stage;

  static Widget poster(TPHomeStage stage) =>
      _TreeStage.forHomeStage(stage).buildPoster();

  @override
  Widget build(BuildContext context) {
    if (stage case final selectedStage?) return _buildAnimation(selectedStage);
    final local = TPLocalProvider.instance;
    return ListenableBuilder(
      listenable: local,
      builder: (context, child) => _buildAnimation(TPHomeStage.current(local)),
    );
  }

  Widget _buildAnimation(TPHomeStage stage) {
    final artwork = _TreeStage.forHomeStage(stage);
    return _TPHomeTreeAnimation(key: ValueKey(artwork), stage: artwork);
  }
}

class _TPHomeTreeAnimation extends StatefulWidget {
  const _TPHomeTreeAnimation({super.key, required this.stage});

  final _TreeStage stage;

  @override
  State<_TPHomeTreeAnimation> createState() => _TPHomeTreeAnimationState();
}

class _TPHomeTreeAnimationState extends State<_TPHomeTreeAnimation>
    with SingleTickerProviderStateMixin {
  static const _spinePath = 'assets/spine/app tree';
  static final _useSpine = !kIsWeb && Platform.isAndroid;
  // 三种树共用取景框，切换阶段时底座保持在同一位置。
  static final _bounds = RawBounds(-335, -364, 660, 724);
  bool get _usePosterSway => !_useSpine && widget.stage == _TreeStage.cash;
  late final _spine = SpineWidgetController();
  late final _sway = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
    value: .5,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final playing =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (_usePosterSway) {
      if (playing && !_sway.isAnimating) _sway.repeat(reverse: true);
      if (!playing) _sway.stop();
    } else if (_useSpine && playing != _spine.isPlaying) {
      if (playing) {
        _spine.resume();
      } else {
        _spine.pause();
      }
    }
  }

  @override
  void dispose() {
    if (_usePosterSway) _sway.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final poster = widget.stage.buildPoster();
    if (MediaQuery.disableAnimationsOf(context)) return poster;

    if (_usePosterSway) {
      return IgnorePointer(
        child: AnimatedBuilder(
          animation: _sway,
          child: poster,
          builder: (context, child) => Transform.rotate(
            alignment: Alignment.bottomCenter,
            angle: (Curves.easeInOut.transform(_sway.value) - .5) * .05,
            child: child,
          ),
        ),
      );
    }
    if (!_useSpine) return poster;

    return IgnorePointer(
      child: TPSpineWidget.fromAsset(
        '$_spinePath/skeleton.atlas.txt',
        '$_spinePath/home-trees.json',
        _spine,
        boundsProvider: _bounds,
        placeholder: poster,
        onLoaded: (drawable) {
          drawable.animationState.setAnimationByName(
            0,
            widget.stage.name,
            true,
          );
          drawable.update(0);
          if (drawable.render().isEmpty) {
            throw StateError('Home tree animation has no visible attachments');
          }
        },
      ),
    );
  }
}
