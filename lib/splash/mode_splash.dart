// attendance_splash_screen.dart

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hr/forms/tour_attendance_screen/tour_screen.dart';
import '../components/color_const.dart';
import '../forms/attendance_screen/attendance_screen.dart'; // AttendanceScreen
// import '../tour/tour_screen.dart'; // TourScreen — uncomment when ready

class AttendanceSplashScreen extends StatefulWidget {
  final bool isTourMode;

  const AttendanceSplashScreen({super.key, required this.isTourMode});

  @override
  State<AttendanceSplashScreen> createState() => _AttendanceSplashScreenState();
}

class _AttendanceSplashScreenState extends State<AttendanceSplashScreen>
    with TickerProviderStateMixin {
  // ── Controllers ─────────────────────────────────────────────────────────
  late final AnimationController _bgController;
  late final AnimationController _iconController;
  late final AnimationController _textController;
  late final AnimationController _pulseController;
  late final AnimationController _particleController;
  late final AnimationController _progressController;
  late final AnimationController _rippleController;

  // ── Animations ───────────────────────────────────────────────────────────
  late final Animation<double> _bgScale;
  late final Animation<double> _iconScale;
  late final Animation<double> _iconRotate;
  late final Animation<double> _titleFade;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _subtitleFade;
  late final Animation<Offset> _subtitleSlide;
  late final Animation<double> _taglineFade;
  late final Animation<double> _pulseFade;
  late final Animation<double> _progressValue;
  late final Animation<double> _ripple;

  bool _navigated = false;

  // ── Theme ────────────────────────────────────────────────────────────────
  bool get _isTour => widget.isTourMode;

  // Primary: kOnPrimary (dark) as background for strong contrast with yellow
  static const Color _kPrimary     = Color(0xFFFEC10F); // yellow
  static const Color _kOnPrimary   = Color(0xFF1A1200); // near-black (bg base)
  static const Color _kPrimaryDark = Color(0xFFD4A00C); // darker yellow

  Color get _primary  => _kPrimary;                  // yellow background
  Color get _accent   => _isTour ? _kPrimaryDark : _kOnPrimary; // dark accent tones
  Color get _surface  => const Color(0xFFFFD54F);    // lighter yellow surface

  // Text colours on yellow bg
  Color get _headlineColor => _kOnPrimary;           // dark text on yellow
  Color get _bodyColor     => _kOnPrimary;           // dark body text
  Color get _dimColor      => _kOnPrimary.withOpacity(0.6); // dimmed dark text

  @override
  void initState() {
    super.initState();

    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _iconController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _textController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4280),
    )..repeat();

    // ── Progress drives the 3-second total navigation wait ──────────────
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500), // fills in ~2.5 s
    );
    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    // ── BG ────────────────────────────────────────────────────────────────
    _bgScale = CurvedAnimation(parent: _bgController, curve: Curves.easeOut);

    // ── Icon ─────────────────────────────────────────────────────────────
    _iconScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _iconController, curve: Curves.elasticOut),
    );
    _iconRotate = Tween<double>(begin: -0.3, end: 0.0).animate(
      CurvedAnimation(parent: _iconController, curve: Curves.easeOut),
    );

    // ── Text ─────────────────────────────────────────────────────────────
    _titleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _textController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );
    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.4),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _textController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );
    _subtitleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _textController,
        curve: const Interval(0.25, 0.7, curve: Curves.easeOut),
      ),
    );
    _subtitleSlide = Tween<Offset>(
      begin: const Offset(0, 0.4),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _textController,
        curve: const Interval(0.25, 0.7, curve: Curves.easeOut),
      ),
    );
    _taglineFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _textController,
        curve: const Interval(0.55, 1.0, curve: Curves.easeOut),
      ),
    );

    // ── Pulse ─────────────────────────────────────────────────────────────
    _pulseFade = Tween<double>(begin: 0.3, end: 0.8).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // ── Progress ─────────────────────────────────────────────────────────
    _progressValue = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _progressController, curve: Curves.easeInOut),
    );

    // ── Ripple ───────────────────────────────────────────────────────────
    _ripple = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _rippleController, curve: Curves.easeOut),
    );

    _startSequence();
  }

  Future<void> _startSequence() async {
    await Future.delayed(const Duration(milliseconds: 100));
    _bgController.forward();
    await Future.delayed(const Duration(milliseconds: 300));
    _iconController.forward();
    await Future.delayed(const Duration(milliseconds: 400));
    _textController.forward();
    await Future.delayed(const Duration(milliseconds: 200));
    _progressController.forward();

    // Total time to navigate ≈ 100+300+400+200+2500 ms ≈ 3.5 s
    // Clamp to exactly 3 s from sequence start with a hard timer:
    Future.delayed(const Duration(milliseconds: 3000), () {
      if (!_navigated) {
        _navigated = true;
        _navigate();
      }
    });

    _progressController.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_navigated) {
        _navigated = true;
        _navigate();
      }
    });
  }

  void _navigate() {
    if (_isTour) {
      Get.off(() => TourAttendanceScreen());
    } else {
      Get.off(() => AttendanceScreen());
    }
  }

  @override
  void dispose() {
    _bgController.dispose();
    _iconController.dispose();
    _textController.dispose();
    _pulseController.dispose();
    _particleController.dispose();
    _progressController.dispose();
    _rippleController.dispose();
    super.dispose();
  }

  // ── Title copy ───────────────────────────────────────────────────────────
  String get _title    => _isTour ? 'Tour Mode'   : 'Office Mode';
  String get _subtitle => _isTour
      ? "You're now tracking\nField Attendance"
      : "You're now tracking\nOffice Attendance";
  String get _tagline  => _isTour
      ? 'Stay checked in wherever your work takes you'
      : 'Your workspace, your schedule — all in one place';
  IconData get _modeIcon =>
      _isTour ? Icons.card_travel_rounded : Icons.apartment_rounded;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: _primary,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Animated gradient background ──────────────────────────────
          AnimatedBuilder(
            animation: _bgScale,
            builder: (_, __) => Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.topLeft,
                  radius: 1.8 * _bgScale.value + 0.2,
                  colors: [
                    _surface,                                         // lighter yellow centre
                    _primary,                                         // kPrimary mid
                    Color.lerp(_primary, _kPrimaryDark, 0.55)!,      // deeper yellow edge
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),

          // ── Subtle golden shimmer overlay ─────────────────────────────
          AnimatedBuilder(
            animation: _pulseController,
            builder: (_, __) => Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.15),
                  radius: 0.65,
                  colors: [
                    _kOnPrimary.withOpacity(_pulseFade.value * 0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // ── Floating geometric particles ──────────────────────────────
          AnimatedBuilder(
            animation: _particleController,
            builder: (_, __) => CustomPaint(
              painter: _ParticlePainter(
                progress: _particleController.value,
                color: _accent,
                isTour: _isTour,
              ),
              size: size,
            ),
          ),

          // ── Ripple rings from center icon ─────────────────────────────
          AnimatedBuilder(
            animation: _ripple,
            builder: (_, __) => Align(
              alignment: const Alignment(0, -0.12),
              child: CustomPaint(
                painter: _RipplePainter(
                  progress: _ripple.value,
                  color: _accent,
                ),
                size: const Size(280, 280),
              ),
            ),
          ),

          // ── Main content ──────────────────────────────────────────────
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(flex: 2),

                // ── Icon with pulse glow ──────────────────────────────
                AnimatedBuilder(
                  animation: Listenable.merge([_iconController, _pulseController]),
                  builder: (_, __) => Transform.rotate(
                    angle: _iconRotate.value,
                    child: Transform.scale(
                      scale: _iconScale.value,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Outer glow ring
                          Container(
                            width: 120,
                            height: 120,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _kOnPrimary.withOpacity(
                                _pulseFade.value * 0.12,
                              ),
                            ),
                          ),
                          // Icon container — dark circle on yellow bg
                          Container(
                            width: 88,
                            height: 88,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _kOnPrimary,          // dark circle
                              border: Border.all(
                                color: _kOnPrimary.withOpacity(0.4),
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: _kOnPrimary.withOpacity(0.25),
                                  blurRadius: 32,
                                  spreadRadius: 4,
                                ),
                              ],
                            ),
                            child: Icon(
                              _modeIcon,
                              color: _kPrimary,            // yellow icon on dark circle
                              size: 40,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 36),

                // ── MODE badge ────────────────────────────────────────
                FadeTransition(
                  opacity: _titleFade,
                  child: SlideTransition(
                    position: _titleSlide,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: _kOnPrimary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: _kOnPrimary.withOpacity(0.40),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        _title.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _kOnPrimary,
                          letterSpacing: 3.5,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // ── Main headline ─────────────────────────────────────
                FadeTransition(
                  opacity: _subtitleFade,
                  child: SlideTransition(
                    position: _subtitleSlide,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: Text(
                        _subtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: _kOnPrimary,    // dark headline on yellow
                          height: 1.25,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // ── Tagline ───────────────────────────────────────────
                FadeTransition(
                  opacity: _taglineFade,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: Text(
                      _tagline,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w400,
                        color: _kOnPrimary.withOpacity(0.70), // soft dark tagline
                        height: 1.55,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ),

                const Spacer(flex: 2),

                // ── Progress bar ──────────────────────────────────────
                FadeTransition(
                  opacity: _taglineFade,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Setting up your workspace…',
                              style: TextStyle(
                                fontSize: 11,
                                color: _kOnPrimary.withOpacity(0.55),
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.2,
                              ),
                            ),
                            AnimatedBuilder(
                              animation: _progressValue,
                              builder: (_, __) => Text(
                                '${(_progressValue.value * 100).toInt()}%',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _kOnPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        AnimatedBuilder(
                          animation: _progressValue,
                          builder: (_, __) => ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: _progressValue.value,
                              minHeight: 4,
                              backgroundColor: _kOnPrimary.withOpacity(0.18),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                _kOnPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 48),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PAINTERS
// ─────────────────────────────────────────────────────────────────────────────

class _ParticlePainter extends CustomPainter {
  final double progress;
  final Color color;
  final bool isTour;

  _ParticlePainter({
    required this.progress,
    required this.color,
    required this.isTour,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    final paint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < 22; i++) {
      final seed = rng.nextDouble();
      final x = rng.nextDouble() * size.width;
      final baseY = rng.nextDouble() * size.height;
      final speed = 0.3 + rng.nextDouble() * 0.7;
      final y = (baseY - progress * speed * size.height * 0.18) % size.height;
      final radius = 1.5 + rng.nextDouble() * 3.5;
      final opacity = 0.10 + seed * 0.22;   // slightly brighter for yellow

      paint.color = color.withOpacity(opacity);

      if (isTour && i % 3 == 0) {
        // Diamond shapes for tour
        final path = Path()
          ..moveTo(x, y - radius * 1.4)
          ..lineTo(x + radius, y)
          ..lineTo(x, y + radius * 1.4)
          ..lineTo(x - radius, y)
          ..close();
        canvas.drawPath(path, paint);
      } else {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter old) => old.progress != progress;
}

class _RipplePainter extends CustomPainter {
  final double progress;
  final Color color;

  _RipplePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2;

    for (int i = 0; i < 3; i++) {
      final delay = i / 3.0;
      final t = ((progress - delay) % 1.0 + 1.0) % 1.0;
      final radius = t * maxRadius;
      final opacity = (1.0 - t) * 0.22;   // slightly more visible on dark bg

      if (opacity <= 0) continue;

      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = color.withOpacity(opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_RipplePainter old) => old.progress != progress;
}