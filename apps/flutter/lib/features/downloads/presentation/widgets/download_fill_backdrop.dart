import 'package:flutter/material.dart';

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
    final aStart = widget.vivid ? 0.36 : 0.16;
    final aEnd = widget.vivid ? 0.56 : 0.28;

    if (widget.isDone) {
      return [
        const Color(0xFF065F46).withValues(alpha: widget.vivid ? 0.30 : 0.15),
        const Color(0xFF059669).withValues(alpha: widget.vivid ? 0.44 : 0.24),
      ];
    }
    if (widget.isFailed) {
      return [
        const Color(0xFF7F1D1D).withValues(alpha: widget.vivid ? 0.30 : 0.16),
        const Color(0xFFB91C1C).withValues(alpha: widget.vivid ? 0.42 : 0.22),
      ];
    }
    if (widget.isPaused) {
      return [
        const Color(0xFF78350F).withValues(alpha: widget.vivid ? 0.26 : 0.14),
        const Color(0xFFB45309).withValues(alpha: widget.vivid ? 0.38 : 0.20),
      ];
    }
    // Eye-comfort OLED dark palette:
    // 0-75%: Deep Ocean Slate -> Calm Cyan-Teal (soothing, zero glare, high contrast)
    // 75-100%: Calm Teal -> Soft Sage-Emerald (fresh, reassuring "almost complete!" feel)
    if (p >= 0.75) {
      return [
        const Color(0xFF0F766E).withValues(alpha: aStart),
        const Color(0xFF10B981).withValues(alpha: aEnd),
      ];
    }
    return [
      const Color(0xFF1E3A5F).withValues(alpha: aStart),
      const Color(0xFF0E7490).withValues(alpha: aEnd),
    ];
  }

  Color _edgeColor(double p) {
    if (widget.isDone) return const Color(0xFF34D399);
    if (widget.isFailed) return const Color(0xFFF87171);
    if (widget.isPaused) return const Color(0xFFFBBF24);
    if (p >= 0.75) return const Color(0xFF34D399);
    return const Color(0xFF38BDF8);
  }

  Color _borderColor(double p) {
    if (widget.isDone) return const Color(0xFF10B981).withValues(alpha: 0.50);
    if (widget.isFailed) return const Color(0xFFF87171).withValues(alpha: 0.45);
    if (widget.isPaused) return const Color(0xFFFBBF24).withValues(alpha: 0.40);
    if (widget.isActive) return _edgeColor(p).withValues(alpha: 0.42);
    return Colors.white24;
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.isDone
        ? 1.0
        : (widget.isActive || widget.isPaused || widget.isFailed)
            ? widget.progress.clamp(widget.isActive ? 0.03 : 0.0, 1.0)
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
          boxShadow: widget.isActive && target >= 0.75
              ? [BoxShadow(color: const Color(0xFF10B981).withValues(alpha: 0.14), blurRadius: 10, spreadRadius: -2)]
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
                            // 100% height calm liquid gradient fill behind the card
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: fillColors,
                                ),
                              ),
                            ),
                            // Subtle silk-glass shimmer sweep while actively downloading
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
                                          Colors.white.withValues(alpha: widget.vivid ? 0.12 : 0.07),
                                          Colors.white.withValues(alpha: 0.0),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            // Soft frosted leading edge while in progress
                            if (widget.isActive && value < 0.995)
                              Align(
                                alignment: Alignment.centerRight,
                                child: Container(
                                  width: 2.0,
                                  decoration: BoxDecoration(
                                    color: edge.withValues(alpha: 0.78),
                                    boxShadow: [
                                      BoxShadow(color: edge.withValues(alpha: 0.45), blurRadius: 6, spreadRadius: 0),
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
