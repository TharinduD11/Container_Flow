import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';

// Round profile photo; shows the person's initials when there is no photo (or it cannot load)
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.userId, this.photoVersion, this.radius = 22});
  final String name;
  final int? userId;
  final String? photoVersion; // photo_updated_at from the API; null = no photo
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join();
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.blueSoft,
      child: Text(
        initials.isEmpty ? '?' : initials.toUpperCase(),
        style: TextStyle(color: const Color(0xFF1059C8), fontWeight: FontWeight.w700, fontSize: radius * 0.7),
      ),
    );
    if (userId == null || photoVersion == null) return fallback;

    return ClipOval(
      child: Image.network(
        Api.photoUrl(userId!, photoVersion!),
        headers: Api.authHeaders,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        semanticLabel: 'Photo of $name',
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (_, child, progress) => progress == null ? child : fallback,
      ),
    );
  }
}
