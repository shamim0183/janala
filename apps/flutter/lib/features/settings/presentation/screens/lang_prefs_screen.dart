/// Settings → Audio & subtitle languages (#16): the same as Normal Janala's card. An order of wanted
/// languages (▲ ▼ ✕, + add) and blocked ones that never come on by themselves, for audio and subtitles.
/// Every control is a focusable button or chip, so the TV remote works (↑ ↓ ← → / OK).
library;

import 'package:flutter/material.dart' hide Title;

import '../../../../ui/app.dart';
import '../../../playback/domain/lang_prefs.dart';

class LangPrefsScreen extends StatelessWidget {
  const LangPrefsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LangPrefsScreen()));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([AppState.langPrefs, AppState.lang]),
        builder: (context, _) => Scaffold(
          backgroundColor: AppTheme.surfaceBg,
          appBar: AppBar(backgroundColor: AppTheme.surfaceBg, surfaceTintColor: Colors.transparent, title: Text(t('Audio & subtitle languages', 'অডিও ও সাবটাইটেলের ভাষা'))),
          body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            _LangList(
              title: t('Audio: preferred order', 'অডিও: পছন্দের ক্রম'),
              empty: t('Not set: the file’s own audio plays (as before).', 'ঠিক করা নেই: ফাইলের নিজের অডিও চলবে (আগের মতো)।'),
              order: AppState.audioLangs,
              block: AppState.audioBlock,
              setOrder: (v) => AppState.audioLangs = v,
              setBlock: (v) => AppState.audioBlock = v,
            ),
            _LangList(
              title: t('Subtitles: preferred order', 'সাবটাইটেল: পছন্দের ক্রম'),
              empty: t('Not set: subtitles as before.', 'ঠিক করা নেই: সাবটাইটেল আগের মতো।'),
              order: AppState.subLangs,
              block: AppState.subBlock,
              setOrder: (v) => AppState.subLangs = v,
              setBlock: (v) => AppState.subBlock = v,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                t('When a video has several languages the player follows this: the first one in your order that the file has. A blocked language is only used if you pick it yourself.',
                    'ভিডিওতে কয়েকটা ভাষা থাকলে প্লেয়ার এটা মানবে: আপনার ক্রমে প্রথম যে ভাষাটা ফাইলে আছে। ব্লক করা ভাষা শুধু আপনি নিজে বেছে নিলে চলবে।'),
                style: const TextStyle(color: Colors.white60),
              ),
            ),
          ]),
        ),
      );
}

class _LangList extends StatelessWidget {
  const _LangList({required this.title, required this.empty, required this.order, required this.block, required this.setOrder, required this.setBlock});
  final String title, empty;
  final List<String> order, block;
  final ValueChanged<List<String>> setOrder, setBlock;

  @override
  Widget build(BuildContext context) {
    final bn = AppState.lang.value == 'bn';
    Widget label(String s) => Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 6), child: Text(s, style: const TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4)));
    Widget chip(String text, bool on, VoidCallback tap) => FilterChip(
          label: Text(text),
          selected: on,
          onSelected: (_) => tap(),
          selectedColor: brand,
          backgroundColor: ink700,
          labelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          side: BorderSide.none,
          showCheckmark: false,
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 22, 16, 6), child: Text(title, style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 14))),
      if (order.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(empty, style: const TextStyle(color: Colors.white60))),
      for (var i = 0; i < order.length; i++)
        ListTile(
          dense: true,
          leading: Text('${bnNum(i + 1)}.', style: const TextStyle(color: Colors.white54)),
          title: Text(langLabel(order[i], bn), style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (i > 0) IconButton(tooltip: t('Up', 'উপরে'), icon: const Icon(Icons.arrow_upward_rounded), onPressed: () => setOrder(moveLang(order, order[i], -1))),
            if (i < order.length - 1) IconButton(tooltip: t('Down', 'নিচে'), icon: const Icon(Icons.arrow_downward_rounded), onPressed: () => setOrder(moveLang(order, order[i], 1))),
            IconButton(tooltip: t('Remove', 'সরান'), icon: const Icon(Icons.close_rounded), onPressed: () => setOrder([...order]..removeAt(i))),
          ]),
        ),
      label(t('ADD', 'যোগ করুন')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final l in kLangs)
            if (!order.contains(l.code) && !block.contains(l.code)) chip('+ ${bn ? l.bn : l.en}', false, () => setOrder([...order, l.code])),
        ]),
      ),
      label(t('BLOCK (NEVER ON BY ITSELF)', 'ব্লক (নিজে থেকে কখনো চালু হবে না)')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          // #16 feedback: a language in your order can't be blocked too (take it out of the order first)
          for (final l in kLangs.where((x) => !order.contains(x.code)))
            chip('${block.contains(l.code) ? '⛔ ' : ''}${bn ? l.bn : l.en}', block.contains(l.code), () {
              if (block.contains(l.code)) {
                setBlock(block.where((x) => x != l.code).toList());
              } else {
                setOrder(order.where((x) => x != l.code).toList());
                setBlock([...block, l.code]);
              }
            }),
        ]),
      ),
    ]);
  }
}
