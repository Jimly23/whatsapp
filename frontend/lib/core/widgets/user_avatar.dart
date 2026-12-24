import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class UserAvatar extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final double radius;
  final bool showOnlineDot;
  final bool isOnline;

  const UserAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.radius = 24,
    this.showOnlineDot = false,
    this.isOnline = false,
  });

  String _initials(String input) {
    final parts = input.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  ImageProvider<Object>? _resolveImageProvider() {
    final raw = avatarUrl;
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('data:image/')) {
      final commaIdx = raw.indexOf(',');
      if (commaIdx != -1) {
        try {
          final Uint8List bytes = base64Decode(raw.substring(commaIdx + 1));
          return MemoryImage(bytes);
        } catch (_) {
          return null;
        }
      }
    }
    return NetworkImage(raw);
  }

  @override
  Widget build(BuildContext context) {
    final imageProvider = _resolveImageProvider();
    return Stack(
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: AppColors.secondaryTeal.withValues(alpha: 0.2),
          backgroundImage: imageProvider,
          child: imageProvider != null
              ? null
              : Text(
                  _initials(name),
                  style: TextStyle(
                    color: AppColors.primaryTeal,
                    fontWeight: FontWeight.bold,
                    fontSize: radius * 0.72,
                  ),
                ),
        ),
        if (showOnlineDot && isOnline)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: radius * 0.52,
              height: radius * 0.52,
              decoration: BoxDecoration(
                color: AppColors.accentGreen,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  width: 2,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
