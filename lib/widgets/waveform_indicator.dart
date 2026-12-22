import 'package:flutter/material.dart';

class WaveformIndicator extends StatefulWidget {
  const WaveformIndicator({
    super.key,
    required this.active,
    this.color = const Color(0xFF0D9488),
    this.size = 24,
  });

  final bool active;
  final Color color;
  final double size;

  @override
  State<WaveformIndicator> createState() => _WaveformIndicatorState();
}

class _WaveformIndicatorState extends State<WaveformIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant WaveformIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final factors = const <double>[0.45, 0.9, 0.65, 1.0, 0.5];

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List<Widget>.generate(factors.length, (i) {
              final phase = (i % 2 == 0)
                  ? _controller.value
                  : (1.0 - _controller.value);
              final scale = (widget.active && !reduceMotion)
                  ? (0.35 + 0.65 * phase)
                  : factors[i];
              return Container(
                width: widget.size * 0.11,
                height: (widget.size * 0.85 * scale).clamp(4.0, widget.size),
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(999),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
