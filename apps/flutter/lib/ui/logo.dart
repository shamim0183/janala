/// The Janala window logo, alive (same drawing as apps/web/public/icon.svg): the green shutters swing
/// open, the red sun of Bangladesh rises, rays and a warm glow fill in, the play button pops — with
/// the intro tune. Used on the splash screen.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';

class AnimatedLogo extends StatelessWidget {
  const AnimatedLogo({super.key, required this.t, this.size = 176});

  /// 0 → 1 over the whole animation
  final double t;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _LogoPainter(t));
}

double _seg(double t, double a, double b, [Curve c = Curves.easeOutCubic]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.t);
  final double t;

  static Path _window() => Path()
    ..moveTo(176, 392)
    ..lineTo(176, 214)
    ..arcToPoint(const Offset(336, 214), radius: const Radius.circular(80))
    ..lineTo(336, 392)
    ..close();

  static Path _poly(List<double> p) {
    final path = Path()..moveTo(p[0], p[1]);
    for (var i = 2; i < p.length; i += 2) {
      path.lineTo(p[i], p[i + 1]);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 512;
    canvas.scale(k);
    // the svg's group transform: grow 16% around (256, 262)
    canvas
      ..translate(256, 262)
      ..scale(1.16)
      ..translate(-256, -262);

    final shutter = _seg(t, 0.0, 0.32, Curves.easeOutBack);
    final sun = _seg(t, 0.18, 0.55);
    final glow = _seg(t, 0.2, 0.7);
    final rays = _seg(t, 0.12, 0.5);
    final play = _seg(t, 0.46, 0.62, Curves.elasticOut);

    // warm glow (breathes softly once it's in)
    final breathe = t >= 0.7 ? 1 + 0.06 * math.sin((t - 0.7) * math.pi * 4) : 1.0;
    canvas.drawCircle(
      const Offset(256, 268),
      210 * breathe,
      Paint()
        ..shader = RadialGradient(colors: [const Color(0xFFFFD58A).withValues(alpha: 0.55 * glow), const Color(0x00FFD58A)])
            .createShader(Rect.fromCircle(center: const Offset(256, 268), radius: 210)),
    );

    // rays turning into place
    if (rays > 0) {
      canvas.save();
      canvas.translate(256, 270);
      canvas.rotate((-20 * (1 - rays)) * math.pi / 180);
      canvas.scale(0.4 + 0.6 * rays);
      for (var i = 0; i < 10; i++) {
        canvas.save();
        canvas.rotate(i * 36 * math.pi / 180);
        canvas.drawPath(_poly([0, 0, -10, -230, 10, -230]), Paint()..color = const Color(0xFFFFD58A).withValues(alpha: (i.isOdd ? 0.07 : 0.12) * rays));
        canvas.restore();
      }
      canvas.restore();
    }

    // the evening sky in the window
    final win = _window();
    canvas.drawPath(
      win,
      Paint()
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE29A), Color(0xFFFFB25B), Color(0xFFF7774A)], stops: [0, .55, 1])
            .createShader(const Rect.fromLTWH(176, 134, 160, 258)),
    );
    canvas.save();
    canvas.clipPath(win);
    // the red sun rising
    canvas.drawCircle(Offset(256, 286 + 120 * (1 - sun)), 62, Paint()..color = const Color(0xFFF42A41));
    // green land
    canvas.drawPath(
      Path()
        ..moveTo(176, 360)
        ..cubicTo(216, 342, 296, 342, 336, 360)
        ..lineTo(336, 400)
        ..lineTo(176, 400)
        ..close(),
      Paint()..color = const Color(0xFF006A4E),
    );
    canvas.restore();

    // play button pops in
    if (play > 0) {
      canvas.save();
      canvas.translate(262, 286);
      canvas.scale(play);
      canvas.translate(-262, -286);
      canvas.drawPath(_poly([241, 258, 241, 314, 287, 286]), Paint()..color = Colors.white);
      canvas.restore();
    }

    // window frame + sill
    final frame = Path()
      ..moveTo(176, 392)
      ..lineTo(176, 214)
      ..arcToPoint(const Offset(336, 214), radius: const Radius.circular(80))
      ..lineTo(336, 392);
    canvas.drawPath(
        frame,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFFFF6E5));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(150, 388, 212, 22), const Radius.circular(11)), Paint()..color = const Color(0xFFFFF6E5));

    // shutters swing open on their hinges (closed = folded over the window)
    void shutterSide({required bool left}) {
      final hinge = left ? 168.0 : 344.0;
      canvas.save();
      canvas.translate(hinge, 0);
      canvas.scale(-1 + 2 * shutter, 1);
      canvas.translate(-hinge, 0);
      final body = left ? _poly([168, 142, 104, 116, 104, 416, 168, 400]) : _poly([344, 142, 408, 116, 408, 416, 344, 400]);
      canvas.drawPath(
        body,
        Paint()
          ..shader = LinearGradient(colors: const [Color(0xFF007A4E), Color(0xFF00A86B)], begin: left ? Alignment.centerLeft : Alignment.centerRight, end: left ? Alignment.centerRight : Alignment.centerLeft)
              .createShader(Rect.fromLTWH(left ? 104 : 344, 116, 64, 300)),
      );
      final shade = Paint()..color = Colors.black.withValues(alpha: 0.18);
      if (left) {
        canvas.drawPath(_poly([118, 150, 156, 162, 156, 246, 118, 236]), shade);
        canvas.drawPath(_poly([118, 268, 156, 276, 156, 364, 118, 374]), shade);
      } else {
        canvas.drawPath(_poly([394, 150, 356, 162, 356, 246, 394, 236]), shade);
        canvas.drawPath(_poly([394, 268, 356, 276, 356, 364, 394, 374]), shade);
      }
      canvas.restore();
    }

    shutterSide(left: true);
    shutterSide(left: false);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.t != t;
}

/// Logo + name + intro tune; calls [onDone] when the animation has played and [ready] is true.
class Splash extends StatefulWidget {
  const Splash({super.key, required this.ready, required this.onDone});
  final ValueNotifier<bool> ready;
  final VoidCallback onDone;

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  Player? tune;
  bool finished = false;

  @override
  void initState() {
    super.initState();
    c.forward();
    c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _maybeDone();
    });
    widget.ready.addListener(_maybeDone);
    _playTune();
    // Safety fallback: never stay frozen on splash even on weird GPU/audio drivers
    Future<void>.delayed(const Duration(milliseconds: 4500), () {
      if (mounted && !finished) {
        finished = true;
        widget.onDone();
      }
    });
  }

  void _maybeDone() {
    if (finished || !c.isCompleted || !widget.ready.value) return;
    finished = true;
    widget.onDone();
  }

  /// the intro tune (quietly skipped if audio can't start, or switched off in Settings: #120). The settings may
  /// not be loaded yet on the splash screen, so it reads the saved switch itself.
  Future<void> _playTune() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!(p.getBool(AppState.introSoundKey) ?? true) || !mounted || finished) return;
      tune = Player();
      await tune!.setVolume(70);
      await tune!.open(Media('asset:///assets/intro.mp3'));
    } catch (_) {}
  }

  @override
  void dispose() {
    widget.ready.removeListener(_maybeDone);
    c.dispose();
    Future.delayed(const Duration(seconds: 2), () => tune?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: AnimatedBuilder(
          animation: c,
          builder: (_, __) {
            final word = _seg(c.value, 0.45, 0.75);
            return Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedLogo(t: c.value, size: 176),
              const SizedBox(height: 22),
              Opacity(
                opacity: word,
                child: Transform.translate(
                  offset: Offset(0, 14 * (1 - word)),
                  // the opening screen shows the name in both scripts: জানালা over JANALA
                  child: Column(children: [
                    const Text('জানালা', style: TextStyle(fontSize: 46, fontWeight: FontWeight.w700, height: 1)),
                    const SizedBox(height: 10),
                    Text('JANALA', style: TextStyle(fontSize: 13, letterSpacing: 7, fontWeight: FontWeight.w800, color: amber.withValues(alpha: 0.95))),
                  ]),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}
