/// The owner's announcements (written in the admin page): a popup, once per post on this device.
/// Picture, title, text, a Copy box (e.g. a bKash number) and a button with a link.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../engine/engine.dart';
import 'app.dart';
import '../features/sync/presentation/widgets/sync_widgets.dart';

class Posts {
  static Timer? _timer;

  /// after What's new; then every 6 hours while the app is open
  static Future<void> start(BuildContext context) async {
    await check(context);
    _timer ??= Timer.periodic(const Duration(hours: 6), (_) {
      if (context.mounted) check(context);
    });
  }

  static List<int> _seen() => (Engine.prefs.getStringList('posts-seen') ?? const []).map(int.tryParse).whereType<int>().toList();

  static Future<void> check(BuildContext context) async {
    try {
      final r = await http.get(dirUri('/v1/posts')).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return;
      final list = ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['posts'] as List? ?? const []).cast<Map>();
      final now = DateTime.now().millisecondsSinceEpoch;
      final me = isDesktop ? 'pc' : 'next';
      final seen = _seen();
      final todo = list.where((p) {
        final aud = '${p['audience'] ?? 'all'}'.split(',');
        return (p['starts'] as num? ?? 0) <= now && (p['ends'] as num? ?? 0) > now && (aud.contains('all') || aud.contains('next') || aud.contains(me)) && !seen.contains(p['id']);
      }).toList();
      if (todo.isEmpty || !context.mounted) return;
      final p = todo.last; // oldest unseen first
      final id = (p['id'] as num).toInt();
      Engine.prefs.setStringList('posts-seen', [...seen.map((e) => '$e'), '$id'].reversed.take(200).toList().reversed.toList());
      _event(id, 'seen');
      await showDialog<void>(context: context, barrierColor: Colors.black.withValues(alpha: 0.8), builder: (_) => _PostCard(p));
    } catch (_) {
      // offline: try again next time
    }
  }

  static void _event(int id, String ev) {
    http.post(dirUri('/v1/posts/ev'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'id': id, 'ev': ev})).catchError((_) => http.Response('', 500));
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard(this.p);
  final Map p;

  @override
  Widget build(BuildContext context) {
    final id = (p['id'] as num).toInt();
    final copy = p['copy'] as String?, link = p['link'] as String?, button = p['button'] as String?;
    final hasImg = p['img'] == true || p['img'] == 1;
    return ValueListenableBuilder<String>(
      valueListenable: AppState.lang,
      builder: (context, lang, _) {
        final bn = lang == 'bn';
        final rawTitleBn = '${p['title_bn'] ?? ''}'.trim();
        final rawBodyBn = '${p['body_bn'] ?? ''}'.trim();
        final title = (bn && rawTitleBn.isNotEmpty) ? rawTitleBn : '${p['title'] ?? ''}';
        final body = (bn && rawBodyBn.isNotEmpty) ? rawBodyBn : '${p['body'] ?? ''}';
        // the buttons speak the post's language: a post written in Bangla gets "পরে", not "Later"
        final postBn = bn || RegExp(r'[\u0980-\u09FF]').hasMatch('$title $body');
        String tp(String en, String b) => postBn ? b : en;
        return Dialog(
          backgroundColor: ink900,
          insetPadding: const EdgeInsets.all(18),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(height: 5, decoration: const BoxDecoration(gradient: LinearGradient(colors: [brand, amber, bdGreen]))),
                if (hasImg)
                  // the whole picture, never cut: full width so writing in it stays readable; a very tall one
                  // is fitted to the height cap, its own blurred colours filling the sides
                  ClipRect(
                    child: Stack(children: [
                      if (!AppState.tv)
                        Positioned.fill(
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                            child: Opacity(opacity: 0.5, child: Image.network('$directoryUrl/v1/posts/img/$id', fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
                          ),
                        ),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * (AppState.tv ? 0.42 : 0.55)),
                        child: Align(
                          heightFactor: 1,
                          child: Image.network('$directoryUrl/v1/posts/img/$id', fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                        ),
                      ),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.campaign_rounded, color: amber, size: 18),
                      const SizedBox(width: 6),
                      Expanded(child: Text(t('FROM JANALA', 'জানালা থেকে'), style: const TextStyle(color: amber, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.5))),
                      const PopupLangToggle(),
                    ]),
                    if (title.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, height: 1.25))),
                    if (body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(body, style: const TextStyle(fontSize: 15, height: 1.5, color: Colors.white70))),
                if (copy != null && copy.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 14),
                    padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12), color: Colors.white.withValues(alpha: 0.04)),
                    child: Row(children: [
                      Expanded(child: SelectableText(copy, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: copy));
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(tp('Copied', 'কপি হয়েছে'))));
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: Text(tp('Copy', 'কপি')),
                      ),
                    ]),
                  ),
                const SizedBox(height: 18),
                if (link != null && link.isNotEmpty) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: brand,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(52),
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () {
                        Posts._event(id, 'click');
                        Navigator.of(context).pop();
                        openUrl(link);
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 19),
                      // a long label wraps onto two centred lines instead of squeezing the icon
                      label: Text(
                        button?.isNotEmpty == true ? button! : tp('Open', 'খুলুন'),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, height: 1.3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        foregroundColor: Colors.white70,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Colors.white12)),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(tp('Later', 'পরে'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                    ),
                  ),
                ] else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(tp('OK', 'ঠিক আছে'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
      },
    );
  }
}
