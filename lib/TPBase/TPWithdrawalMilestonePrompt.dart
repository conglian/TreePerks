import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../TPDialog/TPDialogs.dart';
import '../TPTool/TPLocalProvider.dart';
import '../TPTool/TPLogger.dart';

/// 在当前玩法弹窗收起后，展示已达到的提现信息引导。
class TPWithdrawalMilestonePrompt extends StatefulWidget {
  const TPWithdrawalMilestonePrompt({
    super.key,
    required this.enabled,
    this.deferUntilBalanceChanges = false,
    required this.child,
  });

  static const handledThresholdKey = 'tp_withdrawal_prompt_handled_threshold';

  final bool enabled;
  final bool deferUntilBalanceChanges;
  final Widget child;

  @override
  State<TPWithdrawalMilestonePrompt> createState() =>
      _TPWithdrawalMilestonePromptState();
}

class _TPWithdrawalMilestonePromptState
    extends State<TPWithdrawalMilestonePrompt>
    with WidgetsBindingObserver {
  final _local = TPLocalProvider.instance;
  SharedPreferences? _preferences;
  int _handledThreshold = 0;
  double? _deferredAtBalance;
  bool _isForeground = true;
  bool _scheduled = false;
  bool _showing = false;

  static int _threshold(double balance) {
    if (balance >= 70) return 70;
    return balance >= 40 ? 40 : 0;
  }

  double _savedBalance(SharedPreferences preferences) {
    final balance = preferences.get(_local.tp_dolas_numberName);
    return balance is num && balance.isFinite ? balance.toDouble() : 0;
  }

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    final lifecycle = binding.lifecycleState;
    _isForeground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _local.addListener(_schedule);
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getInt(
        TPWithdrawalMilestonePrompt.handledThresholdKey,
      );
      // Existing installs start at the tier their saved balance already reached.
      final initial = saved ?? _threshold(_savedBalance(preferences));
      if (saved == null &&
          !await preferences.setInt(
            TPWithdrawalMilestonePrompt.handledThresholdKey,
            initial,
          )) {
        ASLogger.instance.warning(
          'Unable to save the withdrawal guide baseline',
        );
      }
      if (!mounted) return;
      _handledThreshold = initial;
      _preferences = preferences;
      _updateDeferral();
      _schedule();
    } catch (error) {
      ASLogger.instance.warning(
        'Unable to restore the withdrawal guide: $error',
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Subscribe to route visibility so a pending tier is retried after a dialog.
    ModalRoute.isCurrentOf(context);
    _schedule();
  }

  @override
  void didUpdateWidget(TPWithdrawalMilestonePrompt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deferUntilBalanceChanges != widget.deferUntilBalanceChanges) {
      _updateDeferral();
    }
    _schedule();
  }

  void _updateDeferral() {
    final preferences = _preferences;
    _deferredAtBalance = widget.deferUntilBalanceChanges && preferences != null
        ? _savedBalance(preferences)
        : null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    _schedule();
  }

  bool get _canShow {
    final preferences = _preferences;
    if (preferences == null) return false;
    final balance = _savedBalance(preferences);
    return mounted &&
        widget.enabled &&
        _isForeground &&
        !_showing &&
        balance != _deferredAtBalance &&
        _threshold(balance) > _handledThreshold;
  }

  void _schedule() {
    if (!_canShow || _scheduled) return;
    _scheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _scheduled = false;
      if (_canShow && ModalRoute.of(context)?.isCurrent == true) {
        unawaited(_show());
      }
    });
    binding.ensureVisualUpdate();
  }

  Future<void> _show() async {
    final preferences = _preferences!;
    final balance = _savedBalance(preferences);
    final level = _threshold(balance);
    _showing = true;
    // A single reward can reach both amounts. One flow handles that increase.
    _handledThreshold = level;
    try {
      await TPDialogs.showWithdrawalMilestone(
        context,
        balance: balance,
        paymentIndex:
            preferences.getInt(_local.tp_account_seled_indexName) ?? 0,
        hasPaymentInformation: () => _local.hasPaymentInformation(preferences),
      );
      if (!await preferences.setInt(
        TPWithdrawalMilestonePrompt.handledThresholdKey,
        level,
      )) {
        ASLogger.instance.warning('Unable to save withdrawal guide progress');
      }
    } catch (error) {
      ASLogger.instance.warning('Unable to show the withdrawal guide: $error');
    } finally {
      _showing = false;
      _schedule();
    }
  }

  @override
  void dispose() {
    _local.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
