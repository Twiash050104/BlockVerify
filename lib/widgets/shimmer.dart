import 'package:flutter/material.dart';

/// A lightweight, dependency-free shimmer sweep (no external package) used
/// as a loading placeholder wherever a screen would otherwise show a bare
/// spinner. Wrap a group of [ShimmerBox] skeletons in one [Shimmer] so the
/// whole group sweeps together as a single light pass, not independently.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            colors: const [Color(0xFFE3E8EF), Color(0xFFF6F8FB), Color(0xFFE3E8EF)],
            stops: const [0.35, 0.5, 0.65],
            begin: Alignment(-3 + t * 6, 0),
            end: Alignment(-1 + t * 6, 0),
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}

/// A single shimmering skeleton block — the building block for a loading
/// placeholder (a line of text, an image thumbnail, a chip...).
class ShimmerBox extends StatelessWidget {
  const ShimmerBox({super.key, this.width, this.height = 14, this.borderRadius = 6});

  final double? width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE3E8EF),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}
