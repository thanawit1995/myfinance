import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../theme/vault_theme.dart';

/// Cute animated floating airplane button in matching sky-blue & white tones.
/// Gently bobs up-and-down and rocks its wings on real devices to look lively,
/// while staying test-safe so `pumpAndSettle` settles cleanly.
class FloatingAirplaneButton extends StatefulWidget {
  final bool isProjectMode;
  final String tooltip;
  final VoidCallback onPressed;

  const FloatingAirplaneButton({
    super.key,
    required this.isProjectMode,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  State<FloatingAirplaneButton> createState() => _FloatingAirplaneButtonState();
}

class _FloatingAirplaneButtonState extends State<FloatingAirplaneButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _idleController;

  @override
  void initState() {
    super.initState();
    _idleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    final isTestBinding =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (!isTestBinding) {
      _idleController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _idleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    final isLumi = VaultTheme.isLumi(context);
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);

    final skyBg = widget.isProjectMode
        ? (isDark ? const Color(0xFF0EA5E9) : const Color(0xFF38BDF8))
        : (isLumi
            ? (isDark ? const Color(0xFF2B2230) : const Color(0xFFF0F9FF))
            : (isDark ? surface : const Color(0xFFF0F9FF)));

    final ringColor = widget.isProjectMode
        ? (isDark ? const Color(0xFFBAE6FD) : Colors.white)
        : (isLumi
            ? (isDark ? const Color(0xFF533F59) : const Color(0xFFBAE6FD))
            : (isDark
                ? border.withValues(alpha: 0.9)
                : const Color(0xFFBAE6FD)));

    return Tooltip(
      message: widget.tooltip,
      child: AnimatedBuilder(
        animation: _idleController,
        builder: (ctx, child) {
          final wave = math.sin(_idleController.value * math.pi);
          final dy = (wave - 0.5) * -6.0;
          final tilt = (wave - 0.5) * 0.11;
          return Transform.translate(
            offset: Offset(0, dy),
            child: Transform.rotate(
              angle: tilt,
              child: child,
            ),
          );
        },
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          elevation: widget.isProjectMode ? 7 : 4,
          shadowColor: const Color(0xFF0284C7)
              .withValues(alpha: widget.isProjectMode ? 0.42 : 0.25),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onPressed,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutBack,
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: widget.isProjectMode
                      ? (isDark
                          ? const [Color(0xFF38BDF8), Color(0xFF0284C7)]
                          : const [Color(0xFF7DD3FC), Color(0xFF0EA5E9)])
                      : [
                          skyBg,
                          isDark
                              ? skyBg.withValues(alpha: 0.95)
                              : const Color(0xFFE0F2FE),
                        ],
                ),
                border: Border.all(
                  color: ringColor,
                  width: widget.isProjectMode ? 1.8 : 1.2,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    bottom: 10,
                    left: 9,
                    child: Container(
                      width: 10,
                      height: 6,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(
                          alpha: widget.isProjectMode ? 0.65 : 0.85,
                        ),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Transform.rotate(
                    angle: widget.isProjectMode ? -0.18 : -0.35,
                    child: CustomPaint(
                      size: const Size(32, 32),
                      painter: _CuteAirplanePainter(
                        wingColor: widget.isProjectMode
                            ? const Color(0xFF0369A1)
                            : const Color(0xFF38BDF8),
                        outlineColor: const Color(0xFF0284C7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft sky-blue & fluffy clouds background shown smoothly behind Quick Add
/// when Special Project Mode is active.
class SkyCloudsBackground extends StatelessWidget {
  final bool isVisible;

  const SkyCloudsBackground({
    super.key,
    required this.isVisible,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = VaultTheme.isDark(context);

    return AnimatedOpacity(
      opacity: isVisible ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOut,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [
                    Color(0xFF0B2545),
                    Color(0xFF133B66),
                    Color(0xFF0F2942),
                  ]
                : const [
                    Color(0xFFBAE6FD),
                    Color(0xFFE0F2FE),
                    Color(0xFFF4FAFF),
                  ],
          ),
        ),
        child: CustomPaint(
          painter: _SkyCloudsBackdropPainter(isDark: isDark),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Launches a big white & sky-blue airplane sweeping diagonally across the
/// full screen surrounded by soft puffy clouds & twin contrails.
Future<void> playSpecialProjectFlightTransition(
  BuildContext context, {
  required TickerProvider vsync,
  required bool entering,
  required VoidCallback onMidpoint,
}) async {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) {
    onMidpoint();
    return;
  }

  final controller = AnimationController(
    vsync: vsync,
    duration: const Duration(milliseconds: 860),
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
                painter: _FlightSkyCloudsPainter(
                  progress: t,
                  entering: entering,
                ),
                child: _BigAirplaneOverlayMarker(
                  progress: t,
                  entering: entering,
                ),
              ),
            );
          },
        ),
      );
    },
  );

  controller.addListener(() {
    if (!midpointTriggered && controller.value >= 0.45) {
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
      ? Offset(-90, size.height * 0.84)
      : Offset(size.width + 90, size.height * 0.16);
  final control = Offset(size.width * 0.48, size.height * 0.34);
  final end = entering
      ? Offset(size.width + 90, size.height * 0.16)
      : Offset(-90, size.height * 0.84);

  return ui.Path()
    ..moveTo(start.dx, start.dy)
    ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
}

class _BigAirplaneOverlayMarker extends StatelessWidget {
  final double progress;
  final bool entering;

  const _BigAirplaneOverlayMarker({
    required this.progress,
    required this.entering,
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

        // _CuteAirplanePainter points UP (angle 0 = north); rotate to follow tangent vector
        final angle = -tangent.angle + math.pi / 2;
        final pulse = 0.88 + math.sin(progress * math.pi) * 0.32;
        final fade = progress > 0.86 ? (1.0 - (progress - 0.86) / 0.14) : 1.0;

        return Stack(
          children: [
            Positioned(
              left: tangent.position.dx - 78,
              top: tangent.position.dy - 78,
              child: Opacity(
                opacity: fade.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: pulse,
                  child: Container(
                    width: 156,
                    height: 156,
                    alignment: Alignment.center,
                    child: Transform.rotate(
                      angle: angle,
                      child: const CustomPaint(
                        size: Size(140, 140),
                        painter: _CuteAirplanePainter(
                          wingColor: Color(0xFF38BDF8),
                          outlineColor: Color(0xFF0284C7),
                          showShadows: true,
                        ),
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

/// Draws a charming chubby white & sky-blue passenger airplane pointing North (up).
class _CuteAirplanePainter extends CustomPainter {
  final Color wingColor;
  final Color outlineColor;
  final bool showShadows;

  const _CuteAirplanePainter({
    required this.wingColor,
    required this.outlineColor,
    this.showShadows = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    if (showShadows) {
      final haloPaint = Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
      canvas.drawCircle(Offset(cx, h * 0.5), w * 0.34, haloPaint);
    }

    final wingFill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          wingColor,
          Color.lerp(wingColor, outlineColor, 0.55)!,
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.fill;

    final wingStroke = Paint()
      ..color = outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.025
      ..strokeJoin = StrokeJoin.round;

    // Main swept rounded wings (sky-blue)
    final mainWings = ui.Path()
      ..moveTo(cx - w * 0.08, h * 0.38)
      ..quadraticBezierTo(w * 0.04, h * 0.50, w * 0.06, h * 0.58)
      ..quadraticBezierTo(w * 0.07, h * 0.62, w * 0.14, h * 0.61)
      ..lineTo(cx - w * 0.07, h * 0.56)
      ..lineTo(cx + w * 0.07, h * 0.56)
      ..lineTo(w * 0.86, h * 0.61)
      ..quadraticBezierTo(w * 0.93, h * 0.62, w * 0.94, h * 0.58)
      ..quadraticBezierTo(w * 0.96, h * 0.50, cx + w * 0.08, h * 0.38)
      ..close();

    // Horizontal tail stabilizers (sky-blue)
    final tailWings = ui.Path()
      ..moveTo(cx - w * 0.05, h * 0.76)
      ..quadraticBezierTo(w * 0.27, h * 0.83, w * 0.27, h * 0.88)
      ..quadraticBezierTo(w * 0.28, h * 0.91, w * 0.35, h * 0.90)
      ..lineTo(cx, h * 0.86)
      ..lineTo(w * 0.65, h * 0.90)
      ..quadraticBezierTo(w * 0.72, h * 0.91, w * 0.73, h * 0.88)
      ..quadraticBezierTo(w * 0.73, h * 0.83, cx + w * 0.05, h * 0.76)
      ..close();

    // White fuselage (rounded cute pill shape tapered gently at nose & tail)
    final bodyPath = ui.Path()
      ..moveTo(cx, h * 0.09)
      ..cubicTo(cx + w * 0.11, h * 0.09, cx + w * 0.14, h * 0.26, cx + w * 0.125, h * 0.56)
      ..cubicTo(cx + w * 0.11, h * 0.76, cx + w * 0.06, h * 0.90, cx, h * 0.91)
      ..cubicTo(cx - w * 0.06, h * 0.90, cx - w * 0.11, h * 0.76, cx - w * 0.125, h * 0.56)
      ..cubicTo(cx - w * 0.14, h * 0.26, cx - w * 0.11, h * 0.09, cx, h * 0.09)
      ..close();

    final bodyFill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: const [
          Colors.white,
          Color(0xFFF8FAFC),
          Color(0xFFDBEAFE),
        ],
      ).createShader(Rect.fromLTWH(cx - w * 0.15, 0, w * 0.3, h));

    final bodyStroke = Paint()
      ..color = outlineColor.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.025;

    // Engines under wings
    final enginePaint = Paint()..color = const Color(0xFF0284C7);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.28, h * 0.49), width: w * 0.07, height: h * 0.12),
        Radius.circular(w * 0.03),
      ),
      enginePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.72, h * 0.49), width: w * 0.07, height: h * 0.12),
        Radius.circular(w * 0.03),
      ),
      enginePaint,
    );

    canvas.drawPath(mainWings, wingFill);
    canvas.drawPath(mainWings, wingStroke);
    canvas.drawPath(tailWings, wingFill);
    canvas.drawPath(tailWings, wingStroke);
    canvas.drawPath(bodyPath, bodyFill);
    canvas.drawPath(bodyPath, bodyStroke);

    // Cute cockpit windshield (sky-blue dark)
    final windshield = ui.Path()
      ..moveTo(cx, h * 0.16)
      ..quadraticBezierTo(cx + w * 0.075, h * 0.17, cx + w * 0.07, h * 0.24)
      ..quadraticBezierTo(cx, h * 0.22, cx - w * 0.07, h * 0.24)
      ..quadraticBezierTo(cx - w * 0.075, h * 0.17, cx, h * 0.16)
      ..close();
    canvas.drawPath(windshield, Paint()..color = const Color(0xFF0369A1));

    // Tail fin stripe
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, h * 0.80), width: w * 0.032, height: h * 0.14),
        Radius.circular(w * 0.02),
      ),
      Paint()..color = wingColor,
    );

    // Cute little window dots on fuselage
    final windowPaint = Paint()..color = const Color(0xFF7DD3FC);
    for (int i = 0; i < 4; i++) {
      final y = h * (0.34 + i * 0.08);
      canvas.drawCircle(Offset(cx - w * 0.06, y), w * 0.017, windowPaint);
      canvas.drawCircle(Offset(cx + w * 0.06, y), w * 0.017, windowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CuteAirplanePainter oldDelegate) =>
      oldDelegate.wingColor != wingColor ||
      oldDelegate.outlineColor != outlineColor ||
      oldDelegate.showShadows != showShadows;
}

class _FlightSkyCloudsPainter extends CustomPainter {
  final double progress;
  final bool entering;

  _FlightSkyCloudsPainter({
    required this.progress,
    required this.entering,
  });

  void _drawFluffyCloud(Canvas canvas, Offset center, double radius, double opacity) {
    final fill = Paint()
      ..color = Colors.white.withValues(alpha: opacity)
      ..style = PaintingStyle.fill;
    final rim = Paint()
      ..color = const Color(0xFFBAE6FD).withValues(alpha: opacity * 0.65)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(center + Offset(0, radius * 0.12), radius * 0.72, rim);
    canvas.drawCircle(center + Offset(-radius * 0.55, radius * 0.18), radius * 0.52, rim);
    canvas.drawCircle(center + Offset(radius * 0.55, radius * 0.18), radius * 0.52, rim);

    canvas.drawCircle(center, radius * 0.70, fill);
    canvas.drawCircle(center + Offset(-radius * 0.52, radius * 0.14), radius * 0.50, fill);
    canvas.drawCircle(center + Offset(radius * 0.52, radius * 0.14), radius * 0.50, fill);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01 || progress >= 0.99) return;

    // Soft translucent sky wash peaking briefly as the big airplane crosses center
    final washAlpha = math.sin(progress * math.pi) * 0.24;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF7DD3FC).withValues(alpha: washAlpha),
    );

    // Puffy white clouds drifting softly around the flight path
    final cloudOpacity = math.sin(progress * math.pi).clamp(0.0, 1.0) * 0.88;
    final drift = (progress - 0.5) * (entering ? -40.0 : 40.0);

    _drawFluffyCloud(
      canvas,
      Offset(size.width * 0.18 + drift, size.height * 0.26),
      34,
      cloudOpacity,
    );
    _drawFluffyCloud(
      canvas,
      Offset(size.width * 0.80 - drift * 0.8, size.height * 0.34),
      38,
      cloudOpacity,
    );
    _drawFluffyCloud(
      canvas,
      Offset(size.width * 0.25 - drift * 0.6, size.height * 0.68),
      30,
      cloudOpacity,
    );
    _drawFluffyCloud(
      canvas,
      Offset(size.width * 0.74 + drift, size.height * 0.72),
      36,
      cloudOpacity,
    );

    // Soft white & sky-blue twin contrail path
    final path = _buildFlightPath(size, entering);
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;

    final metric = metrics.first;
    final head = metric.length * progress;
    final tail = math.max(0.0, head - metric.length * 0.45);
    final segment = metric.extractPath(tail, head);

    final trailFade = (1.0 - (progress - 0.65).clamp(0.0, 0.35) / 0.35);
    canvas.drawPath(
      segment,
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: trailFade * 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawPath(
      segment,
      Paint()
        ..color = Colors.white.withValues(alpha: trailFade * 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _FlightSkyCloudsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.entering != entering;
}

class _SkyCloudsBackdropPainter extends CustomPainter {
  final bool isDark;

  const _SkyCloudsBackdropPainter({required this.isDark});

  void _paintCloudCluster(Canvas canvas, Offset center, double baseR, Paint mainPaint, Paint accentPaint) {
    canvas.drawCircle(center + Offset(-baseR * 0.7, baseR * 0.2), baseR * 0.68, accentPaint);
    canvas.drawCircle(center + Offset(baseR * 0.7, baseR * 0.2), baseR * 0.65, accentPaint);
    canvas.drawCircle(center, baseR, mainPaint);
    canvas.drawCircle(center + Offset(-baseR * 0.65, baseR * 0.16), baseR * 0.66, mainPaint);
    canvas.drawCircle(center + Offset(baseR * 0.65, baseR * 0.16), baseR * 0.63, mainPaint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final mainCloud = Paint()
      ..color = isDark
          ? const Color(0xFFE0F2FE).withValues(alpha: 0.11)
          : Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.fill;
    final softRim = Paint()
      ..color = isDark
          ? const Color(0xFF7DD3FC).withValues(alpha: 0.08)
          : const Color(0xFFBAE6FD).withValues(alpha: 0.55)
      ..style = PaintingStyle.fill;

    // Top-left & top-right surrounding clouds
    _paintCloudCluster(canvas, Offset(size.width * 0.08, 28), 38, mainCloud, softRim);
    _paintCloudCluster(canvas, Offset(size.width * 0.90, 44), 44, mainCloud, softRim);

    // Mid-edge delicate wisps
    _paintCloudCluster(canvas, Offset(-12, size.height * 0.45), 34, mainCloud, softRim);
    _paintCloudCluster(canvas, Offset(size.width + 8, size.height * 0.56), 36, mainCloud, softRim);

    // Bottom rolling cloud bank surrounding the lower area
    _paintCloudCluster(canvas, Offset(size.width * 0.16, size.height - 20), 48, mainCloud, softRim);
    _paintCloudCluster(canvas, Offset(size.width * 0.52, size.height - 6), 44, mainCloud, softRim);
    _paintCloudCluster(canvas, Offset(size.width * 0.86, size.height - 22), 50, mainCloud, softRim);
  }

  @override
  bool shouldRepaint(covariant _SkyCloudsBackdropPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
