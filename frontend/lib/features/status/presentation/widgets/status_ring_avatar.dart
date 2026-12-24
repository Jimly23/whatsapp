import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../domain/status_item.dart';

class StatusRingAvatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final List<StatusItem> items;
  final String currentUserId;
  final double radius;
  final bool showAddBadge;

  const StatusRingAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    required this.items,
    required this.currentUserId,
    this.radius = 26,
    this.showAddBadge = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = (radius + 5) * 2;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (items.isNotEmpty)
            CustomPaint(
              size: Size(size, size),
              painter: _StatusRingPainter(
                items: items,
                currentUserId: currentUserId,
              ),
            ),
          UserAvatar(
            name: name,
            avatarUrl: avatarUrl,
            radius: radius,
          ),
          if (showAddBadge)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: AppColors.accentGreen,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    width: 2,
                  ),
                ),
                child: const Icon(
                  Icons.add,
                  size: 13,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusRingPainter extends CustomPainter {
  final List<StatusItem> items;
  final String currentUserId;

  _StatusRingPainter({
    required this.items,
    required this.currentUserId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final count = items.length;
    if (count == 0) return;

    final rect = Rect.fromLTWH(2, 2, size.width - 4, size.height - 4);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    if (count == 1) {
      paint.color = items.first.isViewedBy(currentUserId)
          ? Colors.grey.shade400
          : AppColors.accentGreen;
      canvas.drawArc(rect, 0, 2 * math.pi, false, paint);
      return;
    }

    const gap = 0.14;
    final sweep = (2 * math.pi - gap * count) / count;
    for (var i = 0; i < count; i++) {
      final startAngle = -math.pi / 2 + i * (sweep + gap);
      paint.color = items[i].isViewedBy(currentUserId)
          ? Colors.grey.shade400
          : AppColors.accentGreen;
      canvas.drawArc(rect, startAngle, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StatusRingPainter oldDelegate) {
    return oldDelegate.items != items ||
        oldDelegate.currentUserId != currentUserId;
  }
}
