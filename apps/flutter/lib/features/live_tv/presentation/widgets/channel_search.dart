/// Search box + 🎤 for live TV. Voice: Android's Google speech dialog (copes well with accents);
/// every guess it returns is tried against the channel names. Windows: type the name.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../ui/app.dart';
import '../../../../ui/tv_keyboard.dart';
import '../../../../ui/widgets.dart';

const _ch = MethodChannel('net.janala.next/update');

bool get voiceAvailable => !kIsWeb && (Platform.isAndroid || Platform.isWindows);

/// Google's speech dialog; returns its guesses (best first), empty if cancelled / not available
Future<List<String>> listenForNames() async {
  if (!voiceAvailable) return const [];
  try {
    final r = await _ch.invokeMethod<List<dynamic>>('voice', {'lang': AppState.lang.value == 'bn' ? 'bn-BD' : 'en-IN'});
    return [for (final x in r ?? const []) if (x is String && x.trim().isNotEmpty) x.trim()];
  } catch (_) {
    return const [];
  }
}

/// Windows 10 / 11: triggers native Voice Typing (Win+H) into the focused search box
Future<void> _startWindowsVoiceTyping() async {
  const ps = r'''
Add-Type -MemberDefinition '[DllImport("user32.dll")] public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);' -Name K -Namespace W
[W.K]::keybd_event(0x5B,0,0,[UIntPtr]::Zero)
[W.K]::keybd_event(0x48,0,0,[UIntPtr]::Zero)
[W.K]::keybd_event(0x48,0,2,[UIntPtr]::Zero)
[W.K]::keybd_event(0x5B,0,2,[UIntPtr]::Zero)
''';
  try {
    await Process.start('powershell', ['-NoProfile', '-WindowStyle', 'Hidden', '-Command', ps]);
  } catch (_) {}
}

class ChannelSearchBar extends StatefulWidget {
  const ChannelSearchBar({super.key, required this.onChanged, this.onSubmit, this.onSpoken, this.glass = false, this.autofocus = false, this.onTouch});

  /// what to look for: what was typed, or every guess from the voice dialog
  final void Function(List<String> queries) onChanged;

  /// Enter in the box / a spoken name: play the best match
  final VoidCallback? onSubmit;

  /// after the voice dialog (the guesses are already passed to onChanged)
  final VoidCallback? onSpoken;
  final bool glass, autofocus;
  final VoidCallback? onTouch;
  @override
  State<ChannelSearchBar> createState() => _ChannelSearchBarState();
}

class _ChannelSearchBarState extends State<ChannelSearchBar> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool listening = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _voice() async {
    widget.onTouch?.call();
    if (!kIsWeb && Platform.isWindows) {
      _focus.requestFocus();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await _startWindowsVoiceTyping();
      return;
    }
    setState(() => listening = true);
    final alts = await listenForNames();
    if (!mounted) return;
    setState(() => listening = false);
    if (alts.isEmpty) return;
    _text.text = alts.first;
    widget.onChanged(alts);
    widget.onSpoken?.call();
    setState(() {});
  }

  void _clear() {
    _debounce?.cancel();
    _text.clear();
    widget.onChanged(const []);
    setState(() {});
  }

  void _onTextChanged(String v) {
    widget.onTouch?.call();
    setState(() {});
    // results follow the typing, but wait for a short pause: thousands of channels are
    // matched (and the hits checked on the ISP) per search, too much for every key on a TV box
    _debounce?.cancel();
    if (v.trim().isEmpty) {
      widget.onChanged(const []);
    } else {
      _debounce = Timer(Duration(milliseconds: AppState.tv ? 220 : 110), () => widget.onChanged([v]));
    }
  }

  Future<void> _openTvKeyboard() async {
    widget.onTouch?.call();
    await showTvKeyboardDialog(
      context,
      controller: _text,
      hint: t('Search channels (any spelling)', 'চ্যানেল খুঁজুন (যেকোনো বানানে)'),
      onChanged: _onTextChanged,
      onSubmit: () {
        _debounce?.cancel();
        if (_text.text.trim().isNotEmpty) widget.onChanged([_text.text]);
        widget.onSubmit?.call();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final fill = widget.glass ? Colors.black.withValues(alpha: 0.5) : ink700;
    return Row(children: [
      Expanded(
        child: SizedBox(
          height: 40,
          child: AppState.tv
              ? Pressable(
                  radius: 22,
                  ringInside: true,
                  onTap: _openTvKeyboard,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                    ),
                    child: Row(children: [
                      const Icon(Icons.search_rounded, size: 20, color: Colors.white70),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _text.text.isNotEmpty
                              ? _text.text
                              : (listening ? t('Listening… say a channel name', 'শুনছি… চ্যানেলের নাম বলুন') : t('Press OK to type channel…', 'OK চেপে চ্যানেল খুঁজুন…')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, color: _text.text.isNotEmpty ? Colors.white : Colors.white54),
                        ),
                      ),
                      const Icon(Icons.keyboard_rounded, size: 18, color: Colors.white60),
                    ]),
                  ),
                )
              : TextField(
                  controller: _text,
                  focusNode: _focus,
                  autofocus: widget.autofocus,
                  onChanged: _onTextChanged,
                  onSubmitted: (v) {
                    _debounce?.cancel();
                    if (v.trim().isNotEmpty) widget.onChanged([v]);
                    widget.onSubmit?.call();
                  },
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: fill,
                    hintText: listening ? t('Listening… say a channel name', 'শুনছি… চ্যানেলের নাম বলুন') : t('Search channels (any spelling)', 'চ্যানেল খুঁজুন (যেকোনো বানানে)'),
                    hintStyle: const TextStyle(color: Colors.white54, fontSize: 13.5),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Colors.white70),
                    suffixIcon: _text.text.isEmpty
                        ? null
                        : IconButton(tooltip: t('Clear', 'মুছুন'), icon: const Icon(Icons.close_rounded, size: 18), onPressed: _clear),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: const BorderSide(color: Colors.white, width: 2)),
                  ),
                ),
        ),
      ),
      if (voiceAvailable) ...[
        const SizedBox(width: 8),
        Tooltip(
          message: !kIsWeb && Platform.isWindows ? t('Voice search (Win+H)', 'ভয়েস সার্চ (Win+H)') : t('Voice search', 'ভয়েস সার্চ'),
          child: Material(
            color: listening ? brand : fill,
            shape: const CircleBorder(),
            child: Pressable(
              radius: 20,
              ringInside: true,
              onTap: _voice,
              child: const SizedBox(width: 40, height: 40, child: Icon(Icons.mic_rounded, size: 20, color: Colors.white)),
            ),
          ),
        ),
      ],
    ]);
  }
}
