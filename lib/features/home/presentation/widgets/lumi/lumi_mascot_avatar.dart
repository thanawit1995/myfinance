import 'package:flutter/material.dart';

/// Widget that displays the fixed Lumi mascot avatar (small icon)
class LumiMascotAvatar extends StatelessWidget {
  final double size;

  const LumiMascotAvatar({
    super.key,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF5C9D).withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border.all(color: const Color(0xFFFFD1E3), width: 1.5),
      ),
      child: ClipOval(
        child: Image.asset(
          'assets/images/lumi_cat_crisp.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const Icon(
            Icons.favorite_rounded,
            color: Color(0xFFFF5C9D),
            size: 24,
          ),
        ),
      ),
    );
  }
}
