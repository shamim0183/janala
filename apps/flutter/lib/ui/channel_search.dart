/// Search box + 🎤 for live TV. Voice: Android's Google speech dialog (copes well with accents);
/// every guess it returns is tried against the channel names. Windows: type the name.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'widgets.dart';

const _ch = MethodChannel('net.janala.next/update');

bool get voiceAvailable => Platform.isAndroid;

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

class ChannelSearchBar extends StatefulWidget {
  const ChannelSearchBar({super.key, required this.onChanged, this.onSubmit, this.onSpoken, this.glass = false, this.onTouch});

  /// what to look for: what was typed, or every guess from the voice dialog
  final void Function(List<String> queries) onChanged;

  /// Enter in the box / a spoken name: play the best match
  final VoidCallback? onSubmit;

  /// after the voice dialog (the guesses are already passed to onChanged)
  final VoidCallback? onSpoken;
  final bool glass;
  final VoidCallback? onTouch;
  @override
  State<ChannelSearchBar> createState() => _ChannelSearchBarState();
}

class _ChannelSearchBarState extends State<ChannelSearchBar> {
  final _text = TextEditingController();
  bool listening = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _voice() async {
    widget.onTouch?.call();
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
    _text.clear();
    widget.onChanged(const []);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final fill = widget.glass ? Colors.black.withValues(alpha: 0.5) : ink700;
    return Row(children: [
      Expanded(
        child: SizedBox(
          height: 40,
          child: TextField(
            controller: _text,
            onChanged: (v) {
              widget.onTouch?.call();
              widget.onChanged(v.trim().isEmpty ? const [] : [v]);
              setState(() {});
            },
            onSubmitted: (_) => widget.onSubmit?.call(),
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
        Material(
          color: listening ? brand : fill,
          shape: const CircleBorder(),
          child: Pressable(
            radius: 20,
            ringInside: true,
            onTap: _voice,
            child: const SizedBox(width: 40, height: 40, child: Icon(Icons.mic_rounded, size: 20, color: Colors.white)),
          ),
        ),
      ],
    ]);
  }
}
