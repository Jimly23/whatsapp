import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../domain/status_item.dart';

class StatusRingAvatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final List<StatusItem> items;
  final String currentUserId;
  final double radius;
  final bool showAddBadge;
  final VoidCallback? onAddTap;

  const StatusRingAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    required this.items,
    required this.currentUserId,
    this.radius = 26,
    this.showAddBadge = false,
    this.onAddTap,
  });

  @override
  Widget build(BuildContext context) {
    final size = (radius + 5.5) * 2;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (items.isNotEmpty)
            CustomPaint(
              size: Size(size, size),
              painter: _InstagramStoryRingPainter(
                items: items,
                currentUserId: currentUserId,
              ),
            ),
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              shape: BoxShape.circle,
            ),
            child: UserAvatar(
              name: name,
              avatarUrl: avatarUrl,
              radius: radius,
            ),
          ),
          if (showAddBadge)
            Positioned(
              right: 0,
              bottom: 0,
              child: GestureDetector(
                onTap: onAddTap,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0095F6),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      width: 2.2,
                    ),
                  ),
                  child: const Icon(
                    Icons.add,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _InstagramStoryRingPainter extends CustomPainter {
  final List<StatusItem> items;
  final String currentUserId;

  _InstagramStoryRingPainter({
    required this.items,
    required this.currentUserId,
  });

  static const _igGradientColors = <Color>[
    Color(0xFFF58529),
    Color(0xFFDD2A7B),
    Color(0xFF8134AF),
    Color(0xFF515BD4),
    Color(0xFFF58529),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final count = items.length;
    if (count == 0) return;

    final rect = Rect.fromLTWH(2, 2, size.width - 4, size.height - 4);
    final shader = const SweepGradient(
      colors: _igGradientColors,
      startAngle: 0,
      endAngle: 2 * math.pi,
    ).createShader(rect);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;

    if (count == 1) {
      final isViewed = items.first.isViewedBy(currentUserId);
      if (isViewed) {
        paint.shader = null;
        paint.color = Colors.grey.shade400;
      } else {
        paint.shader = shader;
      }
      canvas.drawArc(rect, 0, 2 * math.pi, false, paint);
      return;
    }

    const gap = 0.12;
    final sweep = (2 * math.pi - gap * count) / count;
    for (var i = 0; i < count; i++) {
      final startAngle = -math.pi / 2 + i * (sweep + gap);
      final isViewed = items[i].isViewedBy(currentUserId);
      if (isViewed) {
        paint.shader = null;
        paint.color = Colors.grey.shade400;
      } else {
        paint.shader = shader;
      }
      canvas.drawArc(rect, startAngle, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _InstagramStoryRingPainter oldDelegate) {
    return oldDelegate.items != items ||
        oldDelegate.currentUserId != currentUserId;
  }
}
