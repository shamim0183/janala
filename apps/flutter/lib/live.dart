import 'package:flutter/material.dart';

import 'core.dart';
import 'player.dart';
import 'widgets.dart';

const tvGroups = ['Bangla', 'News', 'Sports', 'Hindi', 'Movies', 'Kids', 'Music', 'English', 'Islamic', 'Documentary'];

Future<void> playLive(BuildContext context, List<Meta> list, int i) async {
  final c = list[i];
  final s = (await Api.streams('tv', c.id)).where((x) => x.url != null).toList();
  if (!context.mounted) return;
  if (s.isEmpty) {
    toast(context, t('${c.name} is not available right now', '${c.name} এখন চলছে না'));
    return;
  }
  Navigator.of(context).push(fade(PlayerScreen(item: PlayItem(title: c.name, url: s.first.url!, key: c.id, live: true), channels: list, channelIndex: i)));
}

class LiveView extends StatefulWidget {
  const LiveView({super.key});

  @override
  State<LiveView> createState() => _LiveViewState();
}

class _LiveViewState extends State<LiveView> {
  String? group;
  List<Meta>? items;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load(first: true);
  }

  void _load({bool first = false}) {
    final url = Api.catalogUrl('tv', 'janala-tv', genre: group);
    final c = Api.metas(Api.cached(url));
    if (first) {
      items = c.isEmpty ? null : c;
    } else {
      setState(() => items = c.isEmpty ? null : c);
    }
    failed = false;
    final g = group;
    Api.catalog(url).then((v) {
      if (!mounted || g != group) return;
      setState(() {
        if (v == null) {
          // couldn't load: keep a saved list if there is one, else say so (not "no channels")
          failed = items == null;
          items ??= const [];
        } else {
          items = v;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final i = items;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad, App.tv ? 36 : 16, pad, 12),
        child: Text(t('Live TV', 'লাইভ টিভি'), style: TextStyle(fontSize: App.tv ? 30 : 24, fontWeight: FontWeight.w800)),
      ),
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, padding: EdgeInsets.symmetric(horizontal: pad), children: [
          for (final g in <String?>[null, ...tvGroups])
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Pill(
                label: g ?? t('All', 'সব'),
                primary: g == group,
                onTap: () {
                  if (g == group) return;
                  group = g;
                  _load();
                },
              ),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: i == null
            ? const Center(child: CircularProgressIndicator(color: accent))
            : i.isEmpty && failed
                ? const SizedBox.shrink() // the Retry bar above explains it
                : i.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        t('No live TV found on your ISP yet. Channels appear here once Janala users on your ISP find them.',
                            'আপনার ISP-তে এখনো লাইভ টিভি পাওয়া যায়নি। আপনার ISP-র জানালা ব্যবহারকারীরা চ্যানেল পেলে এখানে দেখাবে।'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white60, height: 1.5),
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: EdgeInsets.fromLTRB(pad, 12, pad, 40),
                    clipBehavior: Clip.none,
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: App.tv ? 230 : 170,
                      childAspectRatio: 1.25,
                      mainAxisSpacing: 18,
                      crossAxisSpacing: 18,
                    ),
                    itemCount: i.length,
                    itemBuilder: (c, n) => ChannelCard(meta: i[n], onTap: () => playLive(c, i, n)),
                  ),
      ),
    ]);
  }
}
