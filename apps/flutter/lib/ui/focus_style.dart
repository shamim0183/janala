/// One look for "the remote / mouse is on this" across Janala Next (TV, PC, phone).
///
/// • Primary (Play): stays the accent colour; hover/focus only brightens it a little and adds
///   a white ring — it never turns white, so it still reads as "Play".
/// • Secondary (Watch later, Favourite, Trailer, Download …): transparent; hover = faint glass,
///   focus (remote / keyboard) = brighter glass + white ring.
/// Focus styles use Material's own WidgetState.focused, which Flutter only shows while the remote
/// or keyboard is used — so a mouse click on PC no longer leaves a button stuck grey.
library;

import 'package:flutter/material.dart';

class JFocus {
  JFocus._();

  static const ring = Colors.white;
  static const ringWidth = 2.5;
  static final hoverFill = Colors.white.withValues(alpha: 0.07);
  static final focusFill = Colors.white.withValues(alpha: 0.14);
  static final pressFill = Colors.white.withValues(alpha: 0.10);
  static final idleBorder = Colors.white.withValues(alpha: 0.22);
  static final hoverBorder = Colors.white.withValues(alpha: 0.5);

  static bool lit(Set<WidgetState> s) => s.contains(WidgetState.focused);
  static bool hover(Set<WidgetState> s) => s.contains(WidgetState.hovered);

  /// the accent made a touch brighter (for hover / focus on the Play button)
  static Color bright(Color c, [double t = 0.12]) => Color.lerp(c, Colors.white, t)!;

  static ButtonStyle primary(Color accent, {bool disabled = false}) => ButtonStyle(
        mouseCursor: WidgetStatePropertyAll(disabled ? SystemMouseCursors.basic : SystemMouseCursors.click),
        backgroundColor: WidgetStateProperty.resolveWith((s) {
          if (disabled || s.contains(WidgetState.disabled)) return Colors.white12;
          if (lit(s)) return bright(accent, 0.14);
          if (hover(s)) return bright(accent, 0.08);
          return accent;
        }),
        foregroundColor: WidgetStatePropertyAll(disabled ? Colors.white38 : Colors.white),
        iconColor: WidgetStatePropertyAll(disabled ? Colors.white38 : Colors.white),
        overlayColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.pressed) ? Colors.black.withValues(alpha: 0.12) : Colors.transparent),
        side: WidgetStateProperty.resolveWith((s) => lit(s) && !disabled ? const BorderSide(color: ring, width: ringWidth) : BorderSide.none),
        elevation: const WidgetStatePropertyAll(0),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      );

  /// [active] = already chosen (e.g. in Watch later): accent icon/border while idle
  static ButtonStyle secondary({bool active = false, Color? accent, double radius = 12}) => ButtonStyle(
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        backgroundColor: WidgetStateProperty.resolveWith((s) => lit(s) ? focusFill : (hover(s) ? hoverFill : Colors.transparent)),
        foregroundColor: WidgetStateProperty.resolveWith((s) => (lit(s) || hover(s) || !active || accent == null) ? Colors.white : accent),
        iconColor: WidgetStateProperty.resolveWith((s) => (active && accent != null) ? accent : Colors.white),
        overlayColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.pressed) ? pressFill : Colors.transparent),
        side: WidgetStateProperty.resolveWith((s) {
          if (lit(s)) return const BorderSide(color: ring, width: ringWidth);
          if (hover(s)) return BorderSide(color: hoverBorder);
          return BorderSide(color: active && accent != null ? accent : idleBorder);
        }),
        elevation: const WidgetStatePropertyAll(0),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius))),
      );
}

/// Listens to a button's states (focused / hovered) so the wrapper can add a soft lift + glow.
class JFocusLift extends StatefulWidget {
  const JFocusLift({super.key, required this.controller, required this.child, this.glow, this.radius = 12, this.scale = 1.02});
  final WidgetStatesController controller;
  final Widget child;
  final Color? glow;
  final double radius, scale;
  @override
  State<JFocusLift> createState() => _JFocusLiftState();
}

class _JFocusLiftState extends State<JFocusLift> {
  bool _lit = false;
  void _on() {
    final v = widget.controller.value.contains(WidgetState.focused);
    if (v != _lit && mounted) setState(() => _lit = v);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_on);
  }

  @override
  void didUpdateWidget(covariant JFocusLift old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_on);
      widget.controller.addListener(_on);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_on);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
        scale: _lit ? widget.scale : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: _lit && widget.glow != null ? [BoxShadow(color: widget.glow!.withValues(alpha: 0.45), blurRadius: 18, spreadRadius: 0)] : null,
          ),
          child: widget.child,
        ),
      );
}
