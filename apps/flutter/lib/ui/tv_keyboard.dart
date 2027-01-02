/// Built-in TV D-pad on-screen keyboard so typing works on EVERY Android TV / Google TV.
/// TV-র রিমোট দিয়ে সার্চ/টাইপ করার কিবোর্ড (Google TV-তে Flutter-এর Gboard বাগ এড়াতে)।
///
/// Why this exists: Flutter's TextField on Google TV / Android TV suffers from upstream engine bugs
/// (flutter/flutter#154924, #177360) where Gboard TV opens but Flutter intercepts D-pad arrows and
/// OK so users cannot navigate letters or type anything. Pure Flutter Pressable keys never lose
/// D-pad focus and show live search results right below the keyboard (like YouTube / Netflix TV).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';

const _kRowNumbers = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];
const _kRowTop = ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'];
const _kRowMid = ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'];
const _kRowBot = ['z', 'x', 'c', 'v', 'b', 'n', 'm'];

/// Appends [text] to [controller] (moving the caret to the end) and notifies [onChanged].
void tvKeyboardInsert(TextEditingController controller, String text, ValueChanged<String> onChanged) {
  final next = controller.text + text;
  controller.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
  onChanged(next);
}

/// Removes the last character from [controller] and notifies [onChanged].
void tvKeyboardBackspace(TextEditingController controller, ValueChanged<String> onChanged) {
  final cur = controller.text;
  if (cur.isEmpty) return;
  final next = cur.substring(0, cur.length - 1);
  controller.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
  onChanged(next);
}

/// Clears [controller] and notifies [onChanged].
void tvKeyboardClear(TextEditingController controller, ValueChanged<String> onChanged) {
  if (controller.text.isEmpty) return;
  controller.clear();
  onChanged('');
}

/// Handles physical USB / Bluetooth keyboard typing on TV screens whose TextField is readOnly.
KeyEventResult tvKeyboardHandleHardwareKey(KeyEvent event, TextEditingController controller, ValueChanged<String> onChanged) {
  if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
  if (event.logicalKey == LogicalKeyboardKey.backspace) {
    tvKeyboardBackspace(controller, onChanged);
    return KeyEventResult.handled;
  }
  final ch = event.character;
  if (ch != null && ch.length == 1 && ch.codeUnitAt(0) >= 32 && ch.codeUnitAt(0) != 127) {
    tvKeyboardInsert(controller, ch, onChanged);
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

/// Compact 4-row QWERTY + digits D-pad keyboard built from high-contrast focusable key tiles.
class TvKeyboard extends StatelessWidget {
  const TvKeyboard({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onDone,
    this.doneLabel,
    this.autofocusFirst = false,
    this.firstKeyNode,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback? onDone;
  final String? doneLabel;
  final bool autofocusFirst;
  /// Optional FocusNode placed on the 'q' key so pressing OK on the search box jumps straight into typing.
  final FocusNode? firstKeyNode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface900,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _keyRow([for (final k in _kRowNumbers) _charKey(k)]),
          const SizedBox(height: 4),
          _keyRow([
            for (var i = 0; i < _kRowTop.length; i++)
              _charKey(_kRowTop[i], autofocus: autofocusFirst && i == 0, focusNode: i == 0 ? firstKeyNode : null),
          ]),
          const SizedBox(height: 4),
          _keyRow([
            for (final k in _kRowMid) _charKey(k),
            _actionKey(
              icon: Icons.backspace_outlined,
              label: null,
              semantics: 'Backspace',
              onTap: () => tvKeyboardBackspace(controller, onChanged),
            ),
          ]),
          const SizedBox(height: 4),
          _keyRow([
            for (final k in _kRowBot) _charKey(k),
            Expanded(
              flex: 2,
              child: _actionKey(
                icon: Icons.space_bar_rounded,
                label: t('Space', 'স্পেস'),
                semantics: 'Space',
                onTap: () => tvKeyboardInsert(controller, ' ', onChanged),
              ),
            ),
            Expanded(
              flex: 1,
              child: _actionKey(
                icon: Icons.delete_sweep_outlined,
                label: null,
                semantics: 'Clear',
                onTap: () => tvKeyboardClear(controller, onChanged),
              ),
            ),
            if (onDone != null)
              Expanded(
                flex: 2,
                child: _actionKey(
                  icon: Icons.search_rounded,
                  label: doneLabel ?? t('Done', 'খুঁজুন'),
                  semantics: 'Done',
                  accent: true,
                  onTap: onDone!,
                ),
              ),
          ]),
        ],
      ),
    );
  }

  Widget _keyRow(List<Widget> children) => Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            children[i],
          ],
        ],
      );

  Widget _charKey(String ch, {bool autofocus = false, FocusNode? focusNode}) => Expanded(
        child: _TvKeyTile(
          autofocus: autofocus,
          focusNode: focusNode,
          onTap: () => tvKeyboardInsert(controller, ch, onChanged),
          builder: (focused) => Text(
            ch,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: focused ? Colors.black : Colors.white),
          ),
        ),
      );

  Widget _actionKey({
    required IconData icon,
    required String? label,
    required String semantics,
    required VoidCallback onTap,
    bool accent = false,
  }) =>
      Semantics(
        label: semantics,
        button: true,
        child: _TvKeyTile(
          accent: accent,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          onTap: onTap,
          builder: (focused) {
            final fg = focused ? Colors.black : Colors.white;
            return Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: fg),
                if (label != null) ...[
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: fg),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      );
}

/// High-contrast YouTube TV-style key tile: turns solid white with black text/icon when focused,
/// and accepts all 4 Android TV OK keys (select, enter, numpadEnter, gameButtonA) + touch/mouse click.
class _TvKeyTile extends StatefulWidget {
  const _TvKeyTile({
    required this.onTap,
    required this.builder,
    this.autofocus = false,
    this.focusNode,
    this.accent = false,
    this.padding = EdgeInsets.zero,
  });

  final VoidCallback onTap;
  final Widget Function(bool focused) builder;
  final bool autofocus;
  final FocusNode? focusNode;
  final bool accent;
  final EdgeInsetsGeometry padding;

  @override
  State<_TvKeyTile> createState() => _TvKeyTileState();
}

class _TvKeyTileState extends State<_TvKeyTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final bg = _focused
        ? Colors.white
        : widget.accent
            ? AppTheme.accent
            : AppTheme.surface800;
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      focusNode: widget.focusNode,
      mouseCursor: SystemMouseCursors.click,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
      },
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
      onShowFocusHighlight: (v) {
        if (mounted && _focused != v) setState(() => _focused = v);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: 36,
          padding: widget.padding,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _focused ? Colors.white : Colors.white12, width: _focused ? 2 : 1),
          ),
          child: widget.builder(_focused),
        ),
      ),
    );
  }
}

/// Modal TV D-pad keyboard dialog for secondary TV inputs (e.g. Live TV channel search).
Future<void> showTvKeyboardDialog(
  BuildContext context, {
  required TextEditingController controller,
  required ValueChanged<String> onChanged,
  required String hint,
  VoidCallback? onSubmit,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Dialog(
        backgroundColor: AppTheme.surfaceBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Colors.white12)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (_, e) => tvKeyboardHandleHardwareKey(e, controller, (v) {
            onChanged(v);
            setModalState(() {});
          }),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.surface800,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Row(children: [
                    const Icon(Icons.search_rounded, size: 20, color: Colors.white70),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        controller.text.isEmpty ? hint : controller.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          color: controller.text.isEmpty ? Colors.white38 : Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                TvKeyboard(
                  controller: controller,
                  autofocusFirst: true,
                  onChanged: (v) {
                    onChanged(v);
                    setModalState(() {});
                  },
                  onDone: () {
                    Navigator.of(ctx).pop();
                    onSubmit?.call();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
