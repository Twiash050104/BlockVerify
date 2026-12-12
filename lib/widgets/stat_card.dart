import 'package:flutter/material.dart';

/// A dashboard summary number that counts up to its value instead of
/// snapping into place — shared by all three role dashboards
/// (manufacturer/hub/customer) so their stat tiles animate consistently.
///
/// Built on [TweenAnimationBuilder], which — after the first build —
/// animates from whatever value it's currently showing to the new [value]
/// on every rebuild, so live stream updates (a new shipment arriving) count
/// up/down smoothly instead of jumping.
class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, required this.color, this.wide = false});

  final String label;
  final int value;
  final Color color;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final countUp = TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, animatedValue, _) => Text(
        '${animatedValue.round()}',
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: color),
      ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: wide
            ? Row(
                children: [
                  countUp,
                  const SizedBox(width: 12),
                  Text(label, style: const TextStyle(color: Colors.black54)),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  countUp,
                  const SizedBox(height: 4),
                  Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12)),
                ],
              ),
      ),
    );
  }
}
