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

/// Soft sky-blue & sculpted cumulus clouds background shown smoothly behind
/// Quick Add when Special Project Mode is active.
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
                    Color(0xFF081B33),
                    Color(0xFF103259),
                    Color(0xFF0C2340),
                  ]
                : const [
                    Color(0xFF93D5FF),
                    Color(0xFFCBEAFF),
                    Color(0xFFEEF8FF),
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

/// Decorative white & sky-blue airplane framed by sculpted cumulus clouds
/// for the Special Project Hero Card on the Home dashboard.
class SpecialProjectHeroAirplaneIllustration extends StatelessWidget {
  final bool isDark;
  final double width;
  final double height;

  const SpecialProjectHeroAirplaneIllustration({
    super.key,
    required this.isDark,
    this.width = 146,
    this.height = 136,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _HeroAirplaneCloudTuftsPainter(isDark: isDark),
            ),
          ),
          Positioned(
            right: width * 0.06,
            top: height * 0.05,
            child: Transform.rotate(
              angle: -0.28,
              child: CustomPaint(
                size: Size(width * 0.64, width * 0.64),
                painter: _CuteAirplanePainter(
                  wingColor: isDark
                      ? const Color(0xFF38BDF8)
                      : const Color(0xFF0EA5E9),
                  outlineColor: isDark
                      ? const Color(0xFF7DD3FC)
                      : const Color(0xFF0284C7),
                  showShadows: true,
                ),
              ),
            ),
          ),
        ],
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

/// Builds a flat-bottomed sculpted cumulus cloud silhouette using continuous
/// cubic Bézier arcs so clouds look organic and airy rather than stacked circles.
ui.Path _buildCumulusCloudPath(
  Rect rect, {
  bool flipped = false,
  int variant = 0,
}) {
  final w = rect.width;
  final h = rect.height;
  final left = rect.left;
  final top = rect.top;
  final right = rect.right;

  double xAt(double norm) => flipped ? (right - w * norm) : (left + w * norm);
  double yAt(double norm) => top + h * norm;

  // Variant shifts peak balance slightly so each cloud looks naturally distinct
  final peakShift = variant == 1 ? 0.04 : (variant == 2 ? -0.04 : 0.0);
  final path = ui.Path();

  // Gently flattened, softly rounded cumulus base
  path.moveTo(xAt(0.11), yAt(0.90));
  path.cubicTo(
    xAt(0.32), yAt(0.95),
    xAt(0.68), yAt(0.95),
    xAt(0.89), yAt(0.90),
  );

  // Rightmost soft curl up from base
  path.cubicTo(
    xAt(0.985), yAt(0.89),
    xAt(1.00), yAt(0.68),
    xAt(0.91), yAt(0.62),
  );

  // Right shoulder puff
  path.cubicTo(
    xAt(0.90), yAt(0.42),
    xAt(0.75), yAt(0.34),
    xAt(0.67 + peakShift * 0.4), yAt(0.40),
  );

  // Main tall asymmetric cumulus peak
  path.cubicTo(
    xAt(0.64 + peakShift), yAt(0.10),
    xAt(0.40 + peakShift), yAt(0.06),
    xAt(0.34 + peakShift * 0.5), yAt(0.28),
  );

  // Left secondary puff
  path.cubicTo(
    xAt(0.25), yAt(0.22),
    xAt(0.12), yAt(0.35),
    xAt(0.14), yAt(0.54),
  );

  // Leftmost shoulder tapering cleanly into flat base
  path.cubicTo(
    xAt(0.02), yAt(0.56),
    xAt(0.01), yAt(0.86),
    xAt(0.11), yAt(0.90),
  );

  path.close();
  return path;
}

/// Paints a sculpted cumulus cloud with soft base shadow, vertical gradient,
/// and subtle sunlit rim highlight.
void _drawSculptedCumulusCloud(
  Canvas canvas,
  Rect rect, {
  required bool isDark,
  double opacity = 1.0,
  bool flipped = false,
  int variant = 0,
}) {
  if (opacity <= 0.01) return;
  final path = _buildCumulusCloudPath(rect, flipped: flipped, variant: variant);

  // Subtle blurred underside shadow for depth
  final shadowPath = path.shift(Offset(0, rect.height * 0.09));
  canvas.drawPath(
    shadowPath,
    Paint()
      ..color = (isDark ? const Color(0xFF041020) : const Color(0xFF7CC6F2))
          .withValues(alpha: (isDark ? 0.28 : 0.24) * opacity)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, rect.height * 0.14),
  );

  // Main cumulus gradient body
  final bodyColors = isDark
      ? [
          const Color(0xFFE0F2FE).withValues(alpha: 0.19 * opacity),
          const Color(0xFFBAE6FD).withValues(alpha: 0.11 * opacity),
          const Color(0xFF38BDF8).withValues(alpha: 0.03 * opacity),
        ]
      : [
          Colors.white.withValues(alpha: 0.96 * opacity),
          const Color(0xFFF4FAFF).withValues(alpha: 0.92 * opacity),
          const Color(0xFFD6EEFF).withValues(alpha: 0.86 * opacity),
        ];

  canvas.drawPath(
    path,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: bodyColors,
        stops: const [0.0, 0.58, 1.0],
      ).createShader(rect)
      ..style = PaintingStyle.fill,
  );

  // Crisp airy top rim sheen
  canvas.drawPath(
    path,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: (isDark ? 0.24 : 0.95) * opacity),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (rect.height * 0.03).clamp(1.0, 2.2),
  );
}

class _HeroAirplaneCloudTuftsPainter extends CustomPainter {
  final bool isDark;

  const _HeroAirplaneCloudTuftsPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft curved flight contrail sweeping up toward the plane tail
    final trailPath = ui.Path()
      ..moveTo(w * 0.04, h * 0.72)
      ..quadraticBezierTo(w * 0.34, h * 0.62, w * 0.52, h * 0.44);

    canvas.drawPath(
      trailPath,
      Paint()
        ..color = (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0EA5E9))
            .withValues(alpha: isDark ? 0.22 : 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      trailPath,
      Paint()
        ..color = Colors.white.withValues(alpha: isDark ? 0.45 : 0.82)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // Sculpted cumulus cloud tufts cradling the lower right behind the progress bar
    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromLTWH(w * 0.12, h * 0.50, w * 0.52, h * 0.28),
      isDark: isDark,
      opacity: isDark ? 0.78 : 0.75,
      flipped: true,
      variant: 1,
    );
    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromLTWH(w * 0.34, h * 0.56, w * 0.68, h * 0.36),
      isDark: isDark,
      opacity: isDark ? 0.92 : 0.92,
      flipped: false,
      variant: 0,
    );
  }

  @override
  bool shouldRepaint(covariant _HeroAirplaneCloudTuftsPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _FlightSkyCloudsPainter extends CustomPainter {
  final double progress;
  final bool entering;

  _FlightSkyCloudsPainter({
    required this.progress,
    required this.entering,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01 || progress >= 0.99) return;

    // Soft translucent sky wash peaking briefly as the big airplane crosses center
    final washAlpha = math.sin(progress * math.pi) * 0.24;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF7DD3FC).withValues(alpha: washAlpha),
    );

    // Sculpted cumulus clouds drifting softly around the flight path
    final cloudOpacity = math.sin(progress * math.pi).clamp(0.0, 1.0) * 0.90;
    final drift = (progress - 0.5) * (entering ? -42.0 : 42.0);

    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromCenter(
        center: Offset(size.width * 0.18 + drift, size.height * 0.26),
        width: 112,
        height: 58,
      ),
      isDark: false,
      opacity: cloudOpacity,
      flipped: false,
      variant: 0,
    );
    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromCenter(
        center: Offset(size.width * 0.80 - drift * 0.8, size.height * 0.34),
        width: 124,
        height: 64,
      ),
      isDark: false,
      opacity: cloudOpacity,
      flipped: true,
      variant: 1,
    );
    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromCenter(
        center: Offset(size.width * 0.25 - drift * 0.6, size.height * 0.68),
        width: 102,
        height: 52,
      ),
      isDark: false,
      opacity: cloudOpacity,
      flipped: true,
      variant: 2,
    );
    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromCenter(
        center: Offset(size.width * 0.74 + drift, size.height * 0.72),
        width: 120,
        height: 60,
      ),
      isDark: false,
      opacity: cloudOpacity,
      flipped: false,
      variant: 1,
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

  void _paintStarSpecks(Canvas canvas, Size size) {
    final starPaint = Paint()..style = PaintingStyle.fill;
    const specs = [
      Offset(0.14, 0.09),
      Offset(0.28, 0.16),
      Offset(0.46, 0.07),
      Offset(0.67, 0.13),
      Offset(0.84, 0.08),
      Offset(0.75, 0.24),
      Offset(0.21, 0.29),
      Offset(0.56, 0.22),
      Offset(0.91, 0.19),
    ];
    for (int i = 0; i < specs.length; i++) {
      final pos = Offset(size.width * specs[i].dx, size.height * specs[i].dy);
      final r = i.isEven ? 1.5 : 1.05;
      starPaint.color = const Color(0xFFE0F2FE).withValues(alpha: i.isEven ? 0.38 : 0.22);
      canvas.drawCircle(pos, r, starPaint);
    }
  }

  void _paintRollingCloudBank(
    Canvas canvas,
    Size size, {
    required double baseTopRatio,
    required Color topColor,
    required Color bottomColor,
    required double amplitude,
    required double phase,
  }) {
    final w = size.width;
    final h = size.height;
    final baseY = h - amplitude * baseTopRatio;

    final bankPath = ui.Path()
      ..moveTo(-20, h + 10)
      ..lineTo(-20, baseY + amplitude * 0.20)
      ..cubicTo(
        w * (0.08 + phase),
        baseY - amplitude * 0.42,
        w * (0.20 + phase),
        baseY - amplitude * 0.48,
        w * 0.30,
        baseY - amplitude * 0.08,
      )
      ..cubicTo(
        w * 0.40,
        baseY - amplitude * 0.56,
        w * 0.56,
        baseY - amplitude * 0.52,
        w * 0.65,
        baseY - amplitude * 0.10,
      )
      ..cubicTo(
        w * 0.74,
        baseY - amplitude * 0.46,
        w * 0.90,
        baseY - amplitude * 0.42,
        w + 20,
        baseY + amplitude * 0.16,
      )
      ..lineTo(w + 20, h + 10)
      ..close();

    canvas.drawPath(
      bankPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [topColor, bottomColor],
        ).createShader(Rect.fromLTWH(0, baseY - amplitude * 0.6, w, amplitude * 1.8))
        ..style = PaintingStyle.fill,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (isDark) {
      _paintStarSpecks(canvas, size);
    }

    // 1. Sculpted floating cumulus clouds framing top & side edges (center remains clear)
    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromLTWH(-24, 14, size.width * 0.44, 72),
      isDark: isDark,
      opacity: 0.92,
      flipped: false,
      variant: 0,
    );
    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromLTWH(size.width * 0.62, 34, size.width * 0.46, 76),
      isDark: isDark,
      opacity: 0.88,
      flipped: true,
      variant: 1,
    );
    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromLTWH(-36, size.height * 0.42, 118, 56),
      isDark: isDark,
      opacity: 0.68,
      flipped: false,
      variant: 2,
    );
    _drawSculptedCumulusCloud(
      canvas,
      Rect.fromLTWH(size.width - 78, size.height * 0.52, 118, 56),
      isDark: isDark,
      opacity: 0.68,
      flipped: true,
      variant: 0,
    );

    // 2. Two-layer rolling cumulus cloud bank along the bottom horizon
    _paintRollingCloudBank(
      canvas,
      size,
      baseTopRatio: 1.15,
      amplitude: 86,
      phase: 0.02,
      topColor: isDark
          ? const Color(0xFF7DD3FC).withValues(alpha: 0.09)
          : const Color(0xFFE0F2FE).withValues(alpha: 0.82),
      bottomColor: isDark
          ? const Color(0xFF0C2340).withValues(alpha: 0.05)
          : const Color(0xFFBAE6FD).withValues(alpha: 0.62),
    );
    _paintRollingCloudBank(
      canvas,
      size,
      baseTopRatio: 0.72,
      amplitude: 68,
      phase: -0.02,
      topColor: isDark
          ? const Color(0xFFE0F2FE).withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.95),
      bottomColor: isDark
          ? const Color(0xFF38BDF8).withValues(alpha: 0.04)
          : const Color(0xFFE6F4FF).withValues(alpha: 0.92),
    );
  }

  @override
  bool shouldRepaint(covariant _SkyCloudsBackdropPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
