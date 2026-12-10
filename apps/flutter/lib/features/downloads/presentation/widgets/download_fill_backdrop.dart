import 'package:flutter/material.dart';

import '../../../../ui/app.dart';

/// Full-height 0% -> 100% animated liquid progress fill rendered *behind* a card
/// or action button, with dynamic color progression (Brand -> Amber -> Glowing
/// Emerald near completion), a glowing leading edge, and a smooth shimmer sheen
/// sweep while actively downloading.
class DownloadFillBackdrop extends StatefulWidget {
  const DownloadFillBackdrop({
    super.key,
    required this.progress,
    required this.isActive,
    required this.isPaused,
    required this.isDone,
    this.isFailed = false,
    this.borderRadius = 12,
    this.vivid = false,
    this.backgroundColor,
    required this.child,
  });

  /// Normalized download progress (0.0 .. 1.0).
  final double progress;
  final bool isActive;
  final bool isPaused;
  final bool isDone;
  final bool isFailed;
  final double borderRadius;

  /// Use stronger fill opacity for compact pill buttons vs. subtle glass fill
  /// for larger list cards.
  final bool vivid;
  final Color? backgroundColor;
  final Widget child;

  @override
  State<DownloadFillBackdrop> createState() => _DownloadFillBackdropState();
}

class _DownloadFillBackdropState extends State<DownloadFillBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _sheen;

  @override
  void initState() {
    super.initState();
    _sheen = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
    if (widget.isActive) _sheen.repeat();
  }

  @override
  void didUpdateWidget(covariant DownloadFillBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !_sheen.isAnimating) {
      _sheen.repeat();
    } else if (!widget.isActive && _sheen.isAnimating) {
      _sheen.stop();
    }
  }

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  List<Color> _fillColors(double p) {
    final aStart = widget.vivid ? 0.58 : 0.24;
    final aEnd = widget.vivid ? 0.84 : 0.42;

    if (widget.isDone) {
      return [
        const Color(0xFF059669).withValues(alpha: widget.vivid ? 0.34 : 0.16),
        bdGreen.withValues(alpha: widget.vivid ? 0.52 : 0.26),
      ];
    }
    if (widget.isFailed) {
      return [
        Colors.redAccent.withValues(alpha: widget.vivid ? 0.28 : 0.14),
        Colors.redAccent.withValues(alpha: widget.vivid ? 0.45 : 0.24),
      ];
    }
    if (widget.isPaused) {
      return [
        const Color(0xFFD97706).withValues(alpha: widget.vivid ? 0.28 : 0.14),
        const Color(0xFFF59E0B).withValues(alpha: widget.vivid ? 0.44 : 0.22),
      ];
    }
    // Dynamic excitement ramp as download progresses toward 100%:
    // 0-50%: Brand Crimson -> Vibrant Orange
    // 50-80%: Warm Amber -> Energetic Emerald
    // 80-100%: Deep Emerald -> Glowing Green ("almost complete!" energy)
    if (p >= 0.80) {
      return [
        const Color(0xFF059669).withValues(alpha: aStart),
        const Color(0xFF22C55E).withValues(alpha: aEnd),
      ];
    }
    if (p >= 0.50) {
      return [
        const Color(0xFFF59E0B).withValues(alpha: aStart),
        const Color(0xFF10B981).withValues(alpha: aEnd),
      ];
    }
    return [
      AppTheme.accent.withValues(alpha: aStart),
      const Color(0xFFF97316).withValues(alpha: aEnd),
    ];
  }

  Color _edgeColor(double p) {
    if (widget.isDone) return bdGreen;
    if (widget.isFailed) return Colors.redAccent;
    if (widget.isPaused) return const Color(0xFFF59E0B);
    if (p >= 0.80) return const Color(0xFF4ADE80);
    if (p >= 0.50) return const Color(0xFF34D399);
    return const Color(0xFFFB923C);
  }

  Color _borderColor(double p) {
    if (widget.isDone) return bdGreen.withValues(alpha: 0.65);
    if (widget.isFailed) return Colors.redAccent.withValues(alpha: 0.5);
    if (widget.isPaused) return const Color(0xFFF59E0B).withValues(alpha: 0.5);
    if (widget.isActive) return _edgeColor(p).withValues(alpha: 0.6);
    return Colors.white24;
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.isDone
        ? 1.0
        : (widget.isActive || widget.isPaused || widget.isFailed)
            ? widget.progress.clamp(widget.isActive ? 0.04 : 0.0, 1.0)
            : 0.0;
    final radius = BorderRadius.circular(widget.borderRadius);
    final edge = _edgeColor(target);

    return ClipRRect(
      borderRadius: radius,
      child: Container(
        decoration: BoxDecoration(
          color: widget.backgroundColor ?? Colors.transparent,
          borderRadius: radius,
          border: Border.all(color: _borderColor(target)),
          boxShadow: widget.isActive && target >= 0.80
              ? [BoxShadow(color: bdGreen.withValues(alpha: 0.22), blurRadius: 14, spreadRadius: -2)]
              : null,
        ),
        child: Stack(
          children: [
            if (target > 0)
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: target),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    final fillColors = _fillColors(value);
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: value.clamp(0.0, 1.0),
                        heightFactor: 1.0,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // 100% height liquid gradient fill behind the card
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: fillColors,
                                ),
                              ),
                            ),
                            // Moving shimmer sheen while actively downloading
                            if (widget.isActive)
                              AnimatedBuilder(
                                animation: _sheen,
                                builder: (context, _) {
                                  final x = -1.4 + (_sheen.value * 2.8);
                                  return DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment(x - 0.55, -0.3),
                                        end: Alignment(x + 0.55, 0.3),
                                        colors: [
                                          Colors.white.withValues(alpha: 0.0),
                                          Colors.white.withValues(alpha: widget.vivid ? 0.26 : 0.13),
                                          Colors.white.withValues(alpha: 0.0),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            // Bright glowing leading edge while in progress
                            if (widget.isActive && value < 0.995)
                              Align(
                                alignment: Alignment.centerRight,
                                child: Container(
                                  width: 2.5,
                                  decoration: BoxDecoration(
                                    color: edge.withValues(alpha: 0.95),
                                    boxShadow: [
                                      BoxShadow(color: edge.withValues(alpha: 0.85), blurRadius: 10, spreadRadius: 1),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            widget.child,
          ],
        ),
      ),
    );
  }
}
