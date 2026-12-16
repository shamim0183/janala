/// The user's own layout: which Home rows show, and which Live TV categories show.
/// Saved on the device (per device: a kids' TV and a dad's phone can look different).
library;

import 'package:flutter/foundation.dart';

import '../core/types.dart';
import '../engine/engine.dart';
import '../features/live_tv/domain/isp_channel_probe.dart' show cleanLiveCategory;

class ViewPrefs {
  ViewPrefs._();

  static const _homeKey = 'home:hidden';
  static const _liveKey = 'live:hidden-cats';

  static ValueNotifier<Set<String>>? _home, _live;

  /// Home row ids the user switched off ('hero', 'live-matches', 'continue', 'hindi', …)
  static ValueNotifier<Set<String>> get homeHidden => _home ??= ValueNotifier((Engine.prefs.getStringList(_homeKey) ?? const <String>[]).toSet());

  /// Live TV categories the user switched off ('Sports', 'News', …)
  static ValueNotifier<Set<String>> get liveHidden => _live ??= ValueNotifier((Engine.prefs.getStringList(_liveKey) ?? const <String>[]).toSet());

  static bool showsHome(String id) => !homeHidden.value.contains(id);
  static bool showsLiveCat(String cat) => !liveHidden.value.contains(cat);

  static void setHome(String id, bool show) => _set(homeHidden, _homeKey, {id}, show);
  static void setHomeAll(Iterable<String> ids, bool show) => _set(homeHidden, _homeKey, ids.toSet(), show);
  static void setLiveCat(String cat, bool show) => _set(liveHidden, _liveKey, {cat}, show);
  static void setLiveAll(Iterable<String> cats, bool show) => _set(liveHidden, _liveKey, cats.toSet(), show);

  static void _set(ValueNotifier<Set<String>> n, String key, Set<String> ids, bool show) {
    final next = {...n.value};
    show ? next.removeAll(ids) : next.addAll(ids);
    n.value = next;
    Engine.prefs.setStringList(key, next.toList());
  }

  /// channels without the categories the user hid
  static List<Channel> liveChannels(List<Channel> all) {
    final h = liveHidden.value;
    if (h.isEmpty) return all;
    return all.where((c) => !h.contains(cleanLiveCategory(c.category))).toList();
  }
}
