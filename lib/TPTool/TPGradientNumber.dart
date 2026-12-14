import 'TPFonts.dart';
import 'TPPaymentConfig.dart';
import 'package:flutter/material.dart';

class TPGradientNumberRoller extends StatefulWidget {
  // 支持num类型（int和double的父类）
  final num value;
  final int duration; // 动画持续时间(毫秒)
  final double fontSize; // 字体大小
  final List<Color> gradientColors; // 渐变颜色列表
  final Color borderColor; // 边线颜色
  final double borderWidth; // 边线宽度
  final int decimalPlaces; // 小数位数，默认2位
  final num currentValue; // 初始值
  final bool showDolas; // 初始值
  final Widget Function(BuildContext, num)? valueBuilder;

  const TPGradientNumberRoller({
    super.key,
    required this.value,
    this.duration = 1000,
    this.fontSize = 24.0,
    this.gradientColors = const [Colors.red, Colors.yellow],
    this.borderColor = Colors.black,
    this.borderWidth = 1.0,
    this.decimalPlaces = 2,
    this.currentValue = 0,
    this.showDolas = true,
    this.valueBuilder,
  });

  @override
  State<TPGradientNumberRoller> createState() => _TPGradientNumberRollerState();
}

class _TPGradientNumberRollerState extends State<TPGradientNumberRoller>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this)
    ..addListener(() {
      setState(() {
        final progress = Curves.easeOut.transform(_controller.value);
        _currentValue = _startValue + (widget.value - _startValue) * progress;
      });
    });
  late num _currentValue = widget.currentValue;
  late num _startValue = _currentValue;
  bool? _reducedMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion == _reducedMotion) return;
    _reducedMotion = reducedMotion;
    _animateToTarget();
  }

  @override
  void didUpdateWidget(TPGradientNumberRoller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value ||
        (widget.duration != oldWidget.duration && _controller.isAnimating)) {
      _animateToTarget();
    }
  }

  void _animateToTarget() {
    _startValue = _currentValue;
    if (_reducedMotion == true ||
        widget.duration <= 0 ||
        _startValue == widget.value) {
      _controller.stop();
      _currentValue = widget.value;
      return;
    }
    _controller.duration = Duration(milliseconds: widget.duration);
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // 格式化数字，根据类型和小数位数处理
  String _formatNumber(num number) {
    return widget.showDolas
        ? TPPaymentConfig.money(number, decimals: widget.decimalPlaces)
        : number.toStringAsFixed(widget.decimalPlaces);
  }

  @override
  Widget build(BuildContext context) {
    final builder = widget.valueBuilder;
    if (builder != null) return builder(context, _currentValue);
    final String displayNumber = _formatNumber(_currentValue);

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: ShaderMask(
        // 渐变遮罩实现文字颜色渐变
        shaderCallback: (bounds) =>
            LinearGradient(colors: widget.gradientColors).createShader(bounds),
        child: Stack(
          children: [
            // 字体边线（通过描边实现）
            Text(
              displayNumber,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: widget.fontSize,
                fontWeight: FontWeight.bold,
                fontFamily: TPFonts.family,
                // 描边样式设置
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = widget.borderWidth
                  ..color = widget.borderColor,
              ),
            ),
            // 渐变填充文字
            Text(
              displayNumber,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: widget.fontSize,
                fontWeight: FontWeight.bold,
                fontFamily: TPFonts.family,
                color: Colors.white, // 颜色会被渐变遮罩覆盖
              ),
            ),
          ],
        ),
      ),
    );
  }
}
