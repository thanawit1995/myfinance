import 'package:flutter/material.dart';
import '../../../../../core/theme/vault_theme.dart';

class LumiTipCard extends StatelessWidget {
  final String message;
  final bool isWarning;
  final VoidCallback? onTap;

  const LumiTipCard({
    super.key,
    required this.message,
    this.isWarning = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color bgColor = isDark
        ? (isWarning ? const Color(0xFF311B20) : const Color(0xFF2B2219))
        : (isWarning ? const Color(0xFFFFEFF2) : const Color(0xFFFFF5E8));

    final Color iconTextColor = isWarning
        ? (isDark ? const Color(0xFFFF8A98) : const Color(0xFFD32F2F))
        : (isDark ? const Color(0xFFFFC166) : const Color(0xFFB45309));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Small upward-pointing triangle tail under the mascot on the right
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 48),
            child: CustomPaint(
              size: const Size(14, 7),
              painter: _SpeechTailPainter(color: bgColor),
            ),
          ),
        ),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    isWarning ? '⚠️' : '💡',
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: isDark ? VaultTheme.primaryText(context) : const Color(0xFF332B32),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: iconTextColor.withValues(alpha: 0.8),
                    size: 17,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SpeechTailPainter extends CustomPainter {
  final Color color;

  const _SpeechTailPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SpeechTailPainter oldDelegate) => oldDelegate.color != color;
}
