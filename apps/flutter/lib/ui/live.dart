/// Live TV: channels from the live servers that work on this internet, grouped by category.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;

import '../core/chan_match.dart';
import '../core/types.dart';
import '../engine/engine.dart';
import 'app.dart';
import 'channel_search.dart';
import 'player.dart';
import 'widgets.dart';

class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  String group = '';
  List<String> query = const [];

  Future<void> _play(Channel c) async {
    final url = await Engine.channelUrl(c);
    if (!mounted) return;
    await playFile(context, PlayItem(title: c.name, file: MediaFile(url: url, name: c.name, format: 'hls'), titleKey: 'live:${c.id}', live: true));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Engine.channels, AppState.lang]),
      builder: (context, _) {
        final all = Engine.channels.value;
        final groups = <String, int>{};
        for (final c in all) {
          final g = c.category?.trim().isNotEmpty == true ? c.category!.trim() : t('Other', 'অন্যান্য');
          groups[g] = (groups[g] ?? 0) + 1;
        }
        final names = groups.keys.toList()..sort((a, b) => groups[b]!.compareTo(groups[a]!));
        final searching = query.isNotEmpty;
        final list = searching ? searchByName<Channel>(all, (c) => c.name, query) : group.isEmpty ? all : all.where((c) => (c.category?.trim() ?? '') == group || (group == t('Other', 'অন্যান্য') && (c.category?.trim().isEmpty ?? true))).toList();
        return Scaffold(
          backgroundColor: bg,
          body: SafeArea(
            bottom: false,
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text(t('Live TV', 'লাইভ টিভি'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                ),
              ),
              const SliverToBoxAdapter(child: StatusStrip()),
              if (all.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(t('No live TV server answered on this internet yet.', 'এই ইন্টারনেটে এখনো কোনো লাইভ টিভি সার্ভার পাওয়া যায়নি।'),
                          textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
                    ),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                    child: ChannelSearchBar(
                      onChanged: (q) => setState(() => query = q),
                      onSubmit: () {
                        final hit = searchByName<Channel>(all, (c) => c.name, query);
                        if (hit.isNotEmpty) _play(hit.first);
                      },
                      onSpoken: () {
                        final hit = searchByName<Channel>(all, (c) => c.name, query);
                        if (hit.isNotEmpty) _play(hit.first);
                      },
                    ),
                  ),
                ),
                if (searching && list.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text(t('No channel sounds like that. Try another spelling or say it again.', 'এমন নামের চ্যানেল পাওয়া যায়নি। অন্য বানানে লিখুন বা আবার বলুন।'), style: const TextStyle(color: Colors.white60)),
                    ),
                  ),
                if (!searching)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 46,
                    child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), children: [
                      for (final g in ['', ...names])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(g.isEmpty ? t('All (${all.length})', 'সব (${bnNum(all.length)})') : g),
                            selected: group == g,
                            onSelected: (_) => setState(() => group = g),
                            selectedColor: Colors.white,
                            labelStyle: TextStyle(color: group == g ? Colors.black : Colors.white, fontWeight: FontWeight.w600),
                            backgroundColor: ink700,
                            side: BorderSide.none,
                            showCheckmark: false,
                          ),
                        ),
                    ]),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 120, childAspectRatio: 0.9, crossAxisSpacing: 10, mainAxisSpacing: 10),
                    delegate: SliverChildBuilderDelegate((_, i) => _ChannelTile(c: list[i], onTap: () => _play(list[i])), childCount: list.length),
                  ),
                ),
              ],
            ]),
          ),
        );
      },
    );
  }
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({required this.c, required this.onTap});
  final Channel c;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: ink800,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Expanded(
              child: c.logo == null
                  ? const Icon(Icons.live_tv_rounded, size: 36, color: Colors.white38)
                  : CachedNetworkImage(imageUrl: c.logo!, fit: BoxFit.contain, errorWidget: (_, __, ___) => const Icon(Icons.live_tv_rounded, size: 36, color: Colors.white38)),
            ),
            const SizedBox(height: 6),
            Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}
