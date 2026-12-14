import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../TPMainVC/TPHomeTree.dart';
import '../TPTool/TPFonts.dart';
import '../TPTool/TPHomeProgress.dart';
import '../TPTool/TPImg.dart';
import '../TPTool/TPLogger.dart';
import '../TPTool/TPPaymentConfig.dart';
import '../TPTool/TPRankData.dart';
import '../TPTool/TPText.dart';
import 'TPDialogWidgets.dart';

enum TPAccountDialogKind {
  insufficientWithdrawal,
  notifications,
  adLimit,
  network,
  adUnavailable,
  settings,
  rankedApple,
}

/// 提现、通知、网络和设置相关弹窗。
class TPAccountDialog extends StatelessWidget {
  const TPAccountDialog({
    super.key,
    required this.kind,
    required this.onClose,
    this.onPrimary,
    this.onSoundEffectsChanged,
    this.onVolumeChanged,
    this.onTerms,
    this.onPrivacy,
  });

  final TPAccountDialogKind kind;
  final VoidCallback onClose;
  final VoidCallback? onPrimary;
  final ValueChanged<bool>? onSoundEffectsChanged;
  final ValueChanged<bool>? onVolumeChanged;
  final VoidCallback? onTerms;
  final VoidCallback? onPrivacy;

  @override
  Widget build(BuildContext context) {
    if (kind == TPAccountDialogKind.settings) {
      return _TPAccountSettings(
        onClose: onClose,
        onSoundEffectsChanged: onSoundEffectsChanged,
        onVolumeChanged: onVolumeChanged,
        onTerms: onTerms,
        onPrivacy: onPrivacy,
      );
    }
    if (kind == TPAccountDialogKind.rankedApple) {
      return TPRankedPlayerDialog(onPressed: onPrimary ?? onClose);
    }
    final notice = switch (kind) {
      // 提现余额不足。
      TPAccountDialogKind.insufficientWithdrawal => const _TPAccountNoticeData(
        title: 'Not Enough To Withdraw Yet',
        copy: 'Keep earning rewards to reach the withdrawal amount.',
        action: 'Spin Now',
        illustration: 'worried',
        artRect: Rect.fromLTWH(176, 194, 158, 158),
        closeY: 639,
      ),
      // 引导开启收益通知。
      TPAccountDialogKind.notifications => const _TPAccountNoticeData(
        title: 'Stay On Top Of Your Earnings',
        copy:
            'Receive cash-out reminders, reward alerts, and important account updates.',
        action: 'Allow',
        illustration: 'bell',
        artRect: Rect.fromLTWH(181, 199, 148, 148),
        closeY: 639,
        secondaryAction: 'Not Now',
      ),
      // 达到当日广告观看上限。
      TPAccountDialogKind.adLimit => const _TPAccountNoticeData(
        title: 'Ad Limit Reached',
        copy: "You've watched all available ads for today. Try again tomorrow",
        action: 'Spin Now',
        illustration: 'ad_limit',
        artRect: Rect.fromLTWH(181, 188, 148, 148),
      ),
      // 网络中断。
      TPAccountDialogKind.network => const _TPAccountNoticeData(
        title: 'No Network Currently',
        copy: 'Large rewards were interrupted',
        action: 'Try Again',
        illustration: 'network',
        artRect: Rect.fromLTWH(169, 180, 172, 172),
      ),
      // 广告暂时不可用。
      TPAccountDialogKind.adUnavailable => const _TPAccountNoticeData(
        title: 'Quick Break—Back Soon !',
        copy: 'more cash coming !',
        action: 'Try Again',
        illustration: 'ad_limit',
        artRect: Rect.fromLTWH(181, 188, 148, 148),
      ),
      _ => throw StateError('Unsupported account notice'),
    };
    return _TPAccountNotice(
      data: notice,
      onPressed: onPrimary ?? onClose,
      onClose: onClose,
    );
  }
}

class _TPAccountNoticeData {
  const _TPAccountNoticeData({
    required this.title,
    required this.copy,
    required this.action,
    required this.illustration,
    required this.artRect,
    this.closeY = 603,
    this.secondaryAction,
  });

  final String title;
  final String copy;
  final String action;
  final String illustration;
  final Rect artRect;
  final double closeY;
  final String? secondaryAction;
}

class _TPAccountNotice extends StatelessWidget {
  const _TPAccountNotice({
    required this.data,
    required this.onPressed,
    required this.onClose,
  });

  final _TPAccountNoticeData data;
  final VoidCallback onPressed;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final secondaryAction = data.secondaryAction;
    final useNoticeDesign = secondaryAction == null;
    return TPDialogStage(
      children: [
        _TPAccountHeader(
          artRect: data.artRect,
          illustration: data.illustration,
          useNoticeDesign: useNoticeDesign,
        ),
        Positioned(
          left: 34,
          top: 303,
          width: 308,
          height: secondaryAction == null ? 264 : 296,
          child: TPDialogMotion(
            child: _TPAccountCard(
              children: [
                Positioned(
                  top: useNoticeDesign ? 63 : 61,
                  left: 12,
                  right: 12,
                  child: TPText(
                    text: data.title,
                    size: 20,
                    color: Colors.black,
                    weight: useNoticeDesign ? FontWeight.w600 : FontWeight.w700,
                  ),
                ),
                Positioned(
                  top: 106,
                  left: useNoticeDesign ? 31 : 28,
                  right: useNoticeDesign ? 31 : 28,
                  child: TPText(
                    text: data.copy,
                    size: 15,
                    color: const Color(0xFF151515),
                    weight: FontWeight.w400,
                    maxLines: 3,
                  ),
                ),
                Positioned(
                  top: 189,
                  left: 36,
                  right: 36,
                  height: 55,
                  child: TPDialogButton(
                    label: data.action,
                    onPressed: onPressed,
                    style: useNoticeDesign
                        ? TPDialogButtonStyle.glossyBlue
                        : TPDialogButtonStyle.blue,
                    labelSize: useNoticeDesign ? 22 : 20,
                  ),
                ),
                if (secondaryAction != null)
                  Positioned(
                    bottom: 1,
                    left: 60,
                    right: 60,
                    height: 44,
                    child: TPUnderlineTextButton(
                      text: secondaryAction,
                      textColor: const Color(0xFF797979),
                      onPressed: onClose,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 166,
          top: data.closeY - 22,
          child: TPDialogCloseButton(
            onPressed: onClose,
            diameter: useNoticeDesign ? 32 : 26,
          ),
        ),
      ],
    );
  }
}

class _TPAccountHeader extends StatelessWidget {
  const _TPAccountHeader({
    required this.artRect,
    required this.illustration,
    this.moneyOffsetY = 0,
    this.useNoticeDesign = false,
  });

  final Rect artRect;
  final String illustration;
  final double moneyOffsetY;
  final bool useNoticeDesign;

  @override
  Widget build(BuildContext context) {
    final isWithdrawal = illustration == 'worried';
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 47,
          top: 274 + moneyOffsetY,
          width: 282,
          height: useNoticeDesign ? 98 : 82,
          child: TPDialogMotion(
            effect: TPDialogEffect.rise,
            child: Transform.rotate(
              angle: useNoticeDesign ? -.0405 : 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: useNoticeDesign
                      ? const Color(0xFF3A57FF)
                      : const Color(0xFF465DFF),
                  borderRadius: BorderRadius.circular(
                    useNoticeDesign ? 16 : 22,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (useNoticeDesign)
          _bill(const Rect.fromLTWH(176, 281, 54, 53), flipX: true),
        Positioned.fromRect(
          rect: artRect,
          child: TPDialogMotion(
            effect: TPDialogEffect.celebration,
            delay: const Duration(milliseconds: 90),
            child: _TPAccountArt(illustration),
          ),
        ),
        if (useNoticeDesign) ...[
          _bill(const Rect.fromLTWH(49, 265, 68, 67), flipX: true),
          _bill(
            const Rect.fromLTWH(99, 280, 54, 53),
            angle: 2.6955,
            flipY: true,
          ),
          _bill(const Rect.fromLTWH(140, 288, 54, 53)),
          _bill(
            isWithdrawal
                ? const Rect.fromLTWH(280, 289, 59, 58)
                : const Rect.fromLTWH(285, 293, 59, 58),
          ),
          _bill(
            const Rect.fromLTWH(121.5, 287, 86, 72),
            angle: 1.2566,
            asset:
                'assets/image/dialog/account/tp_dialog_account_bill_angled.png',
          ),
          _bill(
            const Rect.fromLTWH(62.2, 287.7, 78.7, 37.3),
            angle: -.4281,
            flipY: isWithdrawal,
            asset:
                'assets/image/dialog/account/tp_dialog_account_bill_curved.png',
          ),
        ] else
          for (final (left, top, size, angle) in const [
            (36.0, 263.0, 75.0, -.28),
            (90.0, 275.0, 73.0, .16),
            (145.0, 285.0, 60.0, -.35),
            (293.0, 284.0, 64.0, .26),
          ])
            _bill(
              Rect.fromLTWH(left, top + moneyOffsetY, size, size),
              angle: angle,
            ),
      ],
    );
  }

  Widget _bill(
    Rect rect, {
    double angle = 0,
    bool flipX = false,
    bool flipY = false,
    String asset = 'assets/image/home/tp_home_cash.png',
  }) => Positioned.fromRect(
    rect: rect,
    child: TPDialogMotion(
      effect: TPDialogEffect.rise,
      child: Transform.rotate(
        angle: angle,
        child: Transform.flip(
          flipX: flipX,
          flipY: flipY,
          child: Image.asset(
            asset,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );
}

class _TPAccountCard extends StatelessWidget {
  const _TPAccountCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Color(0xFFFFFEFE)],
        ),
        borderRadius: BorderRadius.circular(25),
      ),
      child: Stack(children: children),
    );
  }
}

/// 设置弹窗的音效与音量开关。
class _TPAccountSettings extends StatefulWidget {
  const _TPAccountSettings({
    required this.onClose,
    this.onSoundEffectsChanged,
    this.onVolumeChanged,
    this.onTerms,
    this.onPrivacy,
  });

  final VoidCallback onClose;
  final ValueChanged<bool>? onSoundEffectsChanged;
  final ValueChanged<bool>? onVolumeChanged;
  final VoidCallback? onTerms;
  final VoidCallback? onPrivacy;

  @override
  State<_TPAccountSettings> createState() => _TPAccountSettingsState();
}

class _TPAccountSettingsState extends State<_TPAccountSettings> {
  static const _termsUrl = String.fromEnvironment('TP_AGREEMENT_URL');
  static const _privacyUrl = String.fromEnvironment('TP_PRIVACY_URL');

  bool _soundEffects = false;
  bool _volume = true;

  static VoidCallback? _openLegalPage(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;

    return () async {
      try {
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          ASLogger.instance.warning('Unable to open TreePerks legal page');
        }
      } catch (error, stackTrace) {
        ASLogger.instance.error(
          'Unable to open TreePerks legal page',
          error: error,
          stackTrace: stackTrace,
        );
      }
    };
  }

  void _setSoundEffects(bool value) {
    setState(() => _soundEffects = value);
    widget.onSoundEffectsChanged?.call(value);
  }

  void _setVolume(bool value) {
    setState(() => _volume = value);
    widget.onVolumeChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    return TPDialogStage(
      children: [
        const _TPAccountHeader(
          illustration: 'gear',
          artRect: Rect.fromLTWH(188, 187, 132, 132),
          moneyOffsetY: -24,
        ),
        Positioned(
          left: 37,
          top: 275,
          width: 308,
          height: 345,
          child: TPDialogMotion(
            child: _TPAccountCard(
              children: [
                const Positioned(
                  left: 20,
                  right: 20,
                  top: 40,
                  child: TPText(
                    text: 'Setting',
                    size: 20,
                    color: Colors.black,
                    weight: FontWeight.w700,
                  ),
                ),
                const Positioned(
                  left: 14,
                  right: 28,
                  top: 81,
                  child: Divider(height: 1, color: Color(0xFFF4F4F4)),
                ),
                Positioned(
                  left: 17,
                  right: 23,
                  top: 96,
                  height: 44,
                  child: _TPAccountSettingSwitch(
                    label: 'Sound Effects',
                    icon: Icons.music_note_rounded,
                    value: _soundEffects,
                    onChanged: _setSoundEffects,
                  ),
                ),
                Positioned(
                  left: 17,
                  right: 23,
                  top: 162,
                  height: 44,
                  child: _TPAccountSettingSwitch(
                    label: 'Volume',
                    icon: Icons.volume_up_rounded,
                    value: _volume,
                    onChanged: _setVolume,
                  ),
                ),
                const Positioned(
                  left: 14,
                  right: 28,
                  top: 216,
                  child: Divider(height: 1, color: Color(0xFFF4F4F4)),
                ),
                Positioned(
                  left: 15,
                  right: 24,
                  top: 231,
                  height: 42,
                  child: _TPAccountLegalButton(
                    label: 'Terms of Service',
                    onPressed: widget.onTerms ?? _openLegalPage(_termsUrl),
                  ),
                ),
                Positioned(
                  left: 15,
                  right: 24,
                  top: 288,
                  height: 42,
                  child: _TPAccountLegalButton(
                    label: 'Privacy Policy',
                    onPressed: widget.onPrivacy ?? _openLegalPage(_privacyUrl),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 166,
          top: 633,
          child: TPDialogCloseButton(onPressed: widget.onClose),
        ),
      ],
    );
  }
}

class _TPAccountSettingSwitch extends StatelessWidget {
  const _TPAccountSettingSwitch({
    required this.label,
    required this.icon,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = value
        ? const [Color(0xFF3342FF), Color(0xFF7A91FF)]
        : const [Color(0xFF514A77), Color(0xFF33416A)];
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 170);
    return Semantics(
      label: label,
      toggled: value,
      button: true,
      onTap: () => onChanged(!value),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        behavior: HitTestBehavior.opaque,
        child: Row(
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFF5F5F5),
              ),
              child: SizedBox.square(
                dimension: 35,
                child: Icon(icon, color: const Color(0xFF404148), size: 23),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TPText(
                text: label,
                size: 15,
                color: const Color(0xFF404148),
                weight: FontWeight.w500,
                align: TextAlign.left,
              ),
            ),
            AnimatedContainer(
              duration: duration,
              width: 79,
              height: 28,
              padding: const EdgeInsets.all(1),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: LinearGradient(colors: colors),
              ),
              child: AnimatedAlign(
                duration: duration,
                curve: Curves.easeInOut,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                  child: SizedBox.square(dimension: 26),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TPAccountLegalButton extends StatelessWidget {
  const _TPAccountLegalButton({required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(26);
    return Material(
      color: const Color(0xFFF4F4F4),
      borderRadius: radius,
      child: InkWell(
        onTap: onPressed,
        borderRadius: radius,
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFF626262),
              fontSize: 16,
              fontWeight: FontWeight.w500,
              fontFamily: TPFonts.family,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
    );
  }
}

/// 首页排行榜玩家详情与美元奖励。
class TPRankedPlayerDialog extends StatelessWidget {
  const TPRankedPlayerDialog({
    super.key,
    this.player,
    this.bulletinAmounts = const [100, 150, 100],
    this.rewardDollars,
    this.watchingAd = false,
    required this.onPressed,
  });

  final TPUserData? player;
  final List<double> bulletinAmounts;
  final double? rewardDollars;
  final bool watchingAd;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final totalEarning = player?.totalEarning;
    final earnings = TPPaymentConfig.money(totalEarning ?? 50);
    final reward = rewardDollars;
    final tree = switch (totalEarning) {
      final double amount when amount >= 100 => TPHomeStage.goldApple,
      final double amount when amount >= 99 => TPHomeStage.redApple,
      null => TPHomeStage.redApple,
      _ => TPHomeStage.cash,
    };
    return TPDialogStage(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 92,
          height: 141,
          child: _TPAccountEarningsBulletins(
            username: player?.username ?? 'Player_aK9x2M',
            amounts: bulletinAmounts,
          ),
        ),
        Positioned(
          left: 69,
          top: 286,
          width: 218,
          height: 218,
          child: TPDialogMotion(
            effect: TPDialogEffect.celebration,
            child: TPHomeTree(stage: tree),
          ),
        ),
        if (reward != null)
          Positioned(
            key: const ValueKey('tp-rank-cash-bubble'),
            left: 17,
            top: 305,
            width: 68,
            child: IgnorePointer(
              child: TPDialogMotion(
                effect: TPDialogEffect.rise,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox.square(
                      dimension: 51,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          TPImg(
                            name: 'assets/image/home/tp_home_button_back.png',
                            size: 51,
                          ),
                          TPImg(
                            name: 'assets/image/home/tp_home_cash.png',
                            size: 34,
                          ),
                        ],
                      ),
                    ),
                    TPText(
                      text: TPPaymentConfig.money(reward),
                      size: 12,
                      color: const Color(0xFF2BDEAE),
                      weight: FontWeight.w700,
                    ),
                  ],
                ),
              ),
            ),
          ),
        Positioned(
          left: 119,
          top: 526,
          width: 213,
          child: TPDialogMotion(
            effect: TPDialogEffect.rise,
            delay: const Duration(milliseconds: 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _TPAccountStats(label: 'Earn Method', value: 'Quiz'),
                const SizedBox(height: 4),
                _TPAccountStats(
                  label: 'Ads Watched',
                  value: '${player?.adsWatched ?? 20}',
                ),
                const SizedBox(height: 4),
                _TPAccountStats(label: 'Total Earnings', value: earnings),
              ],
            ),
          ),
        ),
        Positioned(
          left: 70,
          top: 655,
          width: 235,
          height: 55,
          child: TPDialogMotion(
            effect: TPDialogEffect.rise,
            delay: const Duration(milliseconds: 160),
            child: IgnorePointer(
              ignoring: watchingAd,
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  TPDialogButton(
                    label: reward != null ? 'Swipe Cash' : 'Go to Quiz',
                    onPressed: onPressed,
                  ),
                  if (reward != null)
                    const Positioned(
                      right: 1,
                      top: -14,
                      width: 34,
                      height: 33,
                      child: IgnorePointer(
                        child: FittedBox(child: TPAdBadge()),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 三行弹幕滑出左侧后从右侧继续滚动。
class _TPAccountEarningsBulletins extends StatefulWidget {
  const _TPAccountEarningsBulletins({
    required this.username,
    required this.amounts,
  });

  final String username;
  final List<double> amounts;

  @override
  State<_TPAccountEarningsBulletins> createState() =>
      _TPAccountEarningsBulletinsState();
}

class _TPAccountEarningsBulletinsState
    extends State<_TPAccountEarningsBulletins>
    with SingleTickerProviderStateMixin {
  static const _positions = [(96.0, 0.0), (-13.0, 63.0), (86.0, 118.0)];
  static const _stripWidth = 311.0;
  static final _travel = TPDialogStage.designSize.width + _stripWidth;

  late final _scroll = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll
        ..stop()
        ..value = 0;
    } else if (!_scroll.isAnimating) {
      _scroll.repeat();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ClipRect(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (index, (left, top)) in _positions.indexed)
            Positioned(
              left: 0,
              top: top,
              width: _stripWidth,
              height: 23,
              child: AnimatedBuilder(
                animation: _scroll,
                child: _TPAccountEarningsTicker(
                  username: widget.username,
                  amount: widget.amounts[index],
                ),
                builder: (context, child) => Transform.translate(
                  key: ValueKey('tp-ranked-apple-bulletin-${index + 1}'),
                  offset: Offset(
                    (left + _stripWidth - _travel * _scroll.value) % _travel -
                        _stripWidth,
                    0,
                  ),
                  child: child,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _TPAccountEarningsTicker extends StatelessWidget {
  const _TPAccountEarningsTicker({
    required this.username,
    required this.amount,
  });

  final String username;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFDAE28D).withValues(alpha: .88),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 19),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$username  got 10 right and earned '),
                TextSpan(
                  text: '${TPPaymentConfig.money(amount, decimals: 0)}!',
                  style: const TextStyle(
                    color: Color(0xFF008500),
                    fontWeight: FontWeight.w700,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
            style: const TextStyle(
              color: Color(0xFF001500),
              fontSize: 12,
              fontFamily: TPFonts.family,
            ),
          ),
        ),
      ),
    );
  }
}

class _TPAccountStats extends StatelessWidget {
  const _TPAccountStats({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: '$label : ',
        children: [
          TextSpan(
            text: value,
            style: const TextStyle(
              color: Color(0xFFEBFA11),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
      style: const TextStyle(
        fontFamily: TPFonts.family,
        fontSize: 14,
        color: Colors.white,
        height: 24 / 14,
        letterSpacing: .4,
      ),
    );
  }
}

class _TPAccountArt extends StatelessWidget {
  const _TPAccountArt(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/image/dialog/account/tp_dialog_account_$name.png',
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
  }
}
