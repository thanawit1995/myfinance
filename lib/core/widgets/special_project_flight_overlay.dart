import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../theme/vault_theme.dart';

/// Sleek floating airplane button used to toggle Special Project Mode cleanly
/// without occupying permanent banner space at the top of Quick Add.
class FloatingAirplaneButton extends StatelessWidget {
  final bool isProjectMode;
  final Color projectAccent;
  final String tooltip;
  final VoidCallback onPressed;

  const FloatingAirplaneButton({
    super.key,
    required this.isProjectMode,
    required this.projectAccent,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final normalAccent = VaultTheme.accent(context);

    final bgColor = isProjectMode ? projectAccent : surface;
    final iconColor = isProjectMode
        ? (isDark ? const Color(0xFF1F160A) : Colors.white)
        : normalAccent;
    final ringColor = isProjectMode
        ? projectAccent.withValues(alpha: 0.7)
        : border.withValues(alpha: isDark ? 0.85 : 0.9);

    return Tooltip(
      message: tooltip,
      child: AnimatedScale(
        scale: isProjectMode ? 1.06 : 1.0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          elevation: isProjectMode ? 6 : 3,
          shadowColor: (isProjectMode ? projectAccent : Colors.black)
              .withValues(alpha: isProjectMode ? 0.42 : 0.22),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOut,
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: bgColor,
                border: Border.all(color: ringColor, width: isProjectMode ? 1.4 : 1.0),
              ),
              child: AnimatedRotation(
                turns: isProjectMode ? -0.04 : 0.08,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.flight_rounded,
                  size: 24,
                  color: iconColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Launches a diagonal full-screen airplane flight overlay with a soft contrail
/// curve, switching the mode right as the airplane sweeps across the center.
Future<void> playSpecialProjectFlightTransition(
  BuildContext context, {
  required TickerProvider vsync,
  required bool entering,
  required Color accentColor,
  required VoidCallback onMidpoint,
}) async {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) {
    onMidpoint();
    return;
  }

  final controller = AnimationController(
    vsync: vsync,
    duration: const Duration(milliseconds: 660),
  );

  bool midpointTriggered = false;
  late OverlayEntry entry;

  entry = OverlayEntry(
    builder: (ctx) {
      return IgnorePointer(
        child: AnimatedBuilder(
          animation: controller,
          builder: (ctx, _) {
            final t = Curves.easeInOutCubic.transform(controller.value);
            return SizedBox.expand(
              child: CustomPaint(
                painter: _FlightTrailPainter(
                  progress: t,
                  entering: entering,
                  accentColor: accentColor,
                ),
                child: _FlightPlaneMarker(
                  progress: t,
                  entering: entering,
                  accentColor: accentColor,
                ),
              ),
            );
          },
        ),
      );
    },
  );

  controller.addListener(() {
    if (!midpointTriggered && controller.value >= 0.46) {
      midpointTriggered = true;
      onMidpoint();
    }
  });

  overlay.insert(entry);
  try {
    await controller.forward().orCancel;
  } catch (_) {
    if (!midpointTriggered) {
      midpointTriggered = true;
      onMidpoint();
    }
  } finally {
    if (entry.mounted) {
      entry.remove();
    }
    controller.dispose();
  }
}

ui.Path _buildFlightPath(Size size, bool entering) {
  final start = entering
      ? Offset(-40, size.height * 0.82)
      : Offset(size.width + 40, size.height * 0.16);
  final control = Offset(size.width * 0.48, size.height * 0.36);
  final end = entering
      ? Offset(size.width + 40, size.height * 0.16)
      : Offset(-40, size.height * 0.82);

  return ui.Path()
    ..moveTo(start.dx, start.dy)
    ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
}

class _FlightTrailPainter extends CustomPainter {
  final double progress;
  final bool entering;
  final Color accentColor;

  _FlightTrailPainter({
    required this.progress,
    required this.entering,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.02 || progress >= 0.99) return;
    final path = _buildFlightPath(size, entering);
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;

    final metric = metrics.first;
    final head = metric.length * progress;
    final tail = math.max(0.0, head - metric.length * 0.38);
    final segment = metric.extractPath(tail, head);

    final opacity = (1.0 - (progress - 0.65).clamp(0.0, 0.35) / 0.35) * 0.65;
    final trailPaint = Paint()
      ..color = accentColor.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(segment, trailPaint);
  }

  @override
  bool shouldRepaint(covariant _FlightTrailPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.entering != entering;
}

class _FlightPlaneMarker extends StatelessWidget {
  final double progress;
  final bool entering;
  final Color accentColor;

  const _FlightPlaneMarker({
    required this.progress,
    required this.entering,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final size = constraints.biggest;
        final path = _buildFlightPath(size, entering);
        final metrics = path.computeMetrics().toList();
        if (metrics.isEmpty) return const SizedBox.shrink();

        final metric = metrics.first;
        final tangent = metric.getTangentForOffset(metric.length * progress);
        if (tangent == null) return const SizedBox.shrink();

        // Icons.flight_rounded points straight UP (-pi/2 in math coords);
        // add +pi/2 so its nose tracks the flight vector accurately.
        final angle = -tangent.angle + math.pi / 2;
        final pulse = 1.0 + math.sin(progress * math.pi) * 0.35;
        final fade = progress > 0.85 ? (1.0 - (progress - 0.85) / 0.15) : 1.0;

        return Stack(
          children: [
            Positioned(
              left: tangent.position.dx - 28,
              top: tangent.position.dy - 28,
              child: Opacity(
                opacity: fade.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: pulse,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accentColor.withValues(alpha: 0.18),
                      boxShadow: [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.35),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Transform.rotate(
                      angle: angle,
                      child: Icon(
                        Icons.flight_rounded,
                        size: 32,
                        color: accentColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
