import 'package:flutter/material.dart';
import '../theme/vault_theme.dart';
import 'category_icon_helper.dart';

class ProjectIconGroup {
  final String labelTh;
  final String labelEn;
  final List<String> keys;

  const ProjectIconGroup({
    required this.labelTh,
    required this.labelEn,
    required this.keys,
  });

  String label(bool isThai) => isThai ? labelTh : labelEn;
}

/// Curated icon catalog and badge helper for Special Projects.
class ProjectIconHelper {
  static const String defaultIcon = 'flight';

  static const Map<String, IconData> iconMap = {
    // 1. Travel & Trip (8 icons)
    'flight': Icons.flight_rounded,
    'luggage': Icons.luggage_rounded,
    'beach_access': Icons.beach_access_rounded,
    'landscape': Icons.landscape_rounded,
    'directions_car': Icons.directions_car_rounded,
    'train': Icons.train_rounded,
    'directions_boat': Icons.directions_boat_rounded,
    'hotel': Icons.hotel_rounded,

    // 2. Home, Events & Family (7 icons)
    'home_repair_service': Icons.home_repair_service_rounded,
    'home': Icons.home_rounded,
    'celebration': Icons.celebration_rounded,
    'favorite': Icons.favorite_rounded,
    'child_friendly': Icons.child_friendly_rounded,
    'pets': Icons.pets_rounded,
    'cake': Icons.cake_rounded,

    // 3. Shopping, Goals & Work (10 icons)
    'shopping_bag': Icons.shopping_bag_rounded,
    'camera_alt': Icons.camera_alt_rounded,
    'devices': Icons.devices_rounded,
    'school': Icons.school_rounded,
    'work': Icons.work_rounded,
    'medical_services': Icons.medical_services_rounded,
    'sports_esports': Icons.sports_esports_rounded,
    'card_giftcard': Icons.card_giftcard_rounded,
    'flag': Icons.flag_rounded,
    'star': Icons.star_rounded,
  };

  static const List<ProjectIconGroup> groups = [
    ProjectIconGroup(
      labelTh: 'ท่องเที่ยว & เดินทาง',
      labelEn: 'Travel & Trip',
      keys: [
        'flight',
        'luggage',
        'beach_access',
        'landscape',
        'directions_car',
        'train',
        'directions_boat',
        'hotel',
      ],
    ),
    ProjectIconGroup(
      labelTh: 'บ้าน & อีเวนต์ & ครอบครัว',
      labelEn: 'Home & Events',
      keys: [
        'home_repair_service',
        'home',
        'celebration',
        'favorite',
        'child_friendly',
        'pets',
        'cake',
      ],
    ),
    ProjectIconGroup(
      labelTh: 'ช้อปปิ้ง & เป้าหมาย & งาน',
      labelEn: 'Shopping & Goals',
      keys: [
        'shopping_bag',
        'camera_alt',
        'devices',
        'school',
        'work',
        'medical_services',
        'sports_esports',
        'card_giftcard',
        'flag',
        'star',
      ],
    ),
  ];

  static IconData getIcon(String? iconName) {
    if (iconName != null && iconName.isNotEmpty) {
      final matched = iconMap[iconName] ?? CategoryIconHelper.iconMap[iconName];
      if (matched != null) return matched;
    }
    return Icons.flight_rounded;
  }

  static Widget buildProjectBadge(
    BuildContext context, {
    String? iconName,
    double size = 38,
    double iconSize = 20,
    Color? accentColor,
  }) {
    final isDark = VaultTheme.isDark(context);
    final resolvedAccent = accentColor ??
        (isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0284C7));
    final bgColor = isDark
        ? resolvedAccent.withValues(alpha: 0.18)
        : resolvedAccent.withValues(alpha: 0.12);
    final borderColor = isDark
        ? resolvedAccent.withValues(alpha: 0.38)
        : resolvedAccent.withValues(alpha: 0.28);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: borderColor, width: 0.9),
      ),
      alignment: Alignment.center,
      child: Icon(
        getIcon(iconName),
        size: iconSize,
        color: resolvedAccent,
      ),
    );
  }
}
