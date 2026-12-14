import 'package:flutter/widgets.dart';

import 'TPGradientNumber.dart';
import 'TPLocalProvider.dart';
import 'TPPaymentConfig.dart';
import 'TPResponsive.dart';

class TPDollarBalance extends StatelessWidget {
  const TPDollarBalance({
    super.key,
    required this.style,
    this.dollarStyle,
    this.align = TextAlign.start,
  }) : builder = null,
       startingBalance = null,
       rollMilliseconds = 1000;

  /// 多处余额文字和进度条使用同一个正在滚动的金额。
  const TPDollarBalance.builder({
    super.key,
    required this.builder,
    this.startingBalance,
    this.rollMilliseconds = 1000,
  }) : style = const TextStyle(),
       dollarStyle = null,
       align = TextAlign.start;

  final TextStyle style;
  final TextStyle? dollarStyle;
  final TextAlign align;
  final Widget Function(BuildContext, double)? builder;
  final double? startingBalance;
  final int rollMilliseconds;

  static Widget label(
    double value, {
    required TextStyle style,
    TextStyle? dollarStyle,
    TextAlign align = TextAlign.start,
  }) {
    final amount = TPPaymentConfig.money(value);
    return TPFitText(
      align: align,
      span: TextSpan(
        style: style,
        children: [
          TextSpan(text: amount[0], style: dollarStyle),
          TextSpan(text: amount.substring(1)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final local = TPLocalProvider.instance;
    return ListenableBuilder(
      listenable: local,
      builder: (context, child) {
        final balance = local.tp_dolas_number;
        return TPGradientNumberRoller(
          value: balance,
          currentValue: startingBalance ?? balance,
          duration: rollMilliseconds,
          valueBuilder: (context, amount) =>
              builder?.call(context, amount.toDouble()) ??
              label(
                amount.toDouble(),
                style: style,
                dollarStyle: dollarStyle,
                align: align,
              ),
        );
      },
    );
  }
}
