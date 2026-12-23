/// The user's own layout: which Home rows show, and which Live TV categories show.
/// Saved on the device (per device: a kids' TV and a dad's phone can look different).
library;

import 'package:flutter/foundation.dart';

import '../core/types.dart';
import '../engine/engine.dart';
import '../engine/live_switch.dart' show liveKey;
import '../features/live_tv/domain/live_cats.dart' show currentHidden, isLiveHidden, liveInfo;

/// [defaults] re-ordered by [saved]. Ids not in [saved] (e.g. a row added in a later update)
/// go right after the row they follow by default, so nothing ever disappears.
List<String> applyOrder(List<String> defaults, List<String> saved) {
  if (saved.isEmpty) return List.of(defaults);
  final known = defaults.toSet();
  final out = <String>[for (final id in saved) if (known.contains(id)) id];
  final placed = out.toSet();
  for (var i = 0; i < defaults.length; i++) {
    final id = defaults[i];
    if (placed.contains(id)) continue;
    var at = 0;
    for (var j = i - 1; j >= 0; j--) {
      final k = out.indexOf(defaults[j]);
      if (k >= 0) {
        at = k + 1;
        break;
      }
    }
    out.insert(at, id);
    placed.add(id);
  }
  return out;
}

/// [list] with [id] moved [delta] places; null when it can't move (already first / last, or not there).
List<String>? moveInList(List<String> list, String id, int delta) {
  final i = list.indexOf(id);
  final j = i + delta;
  if (i < 0 || delta == 0 || j < 0 || j >= list.length) return null;
  final next = List.of(list)..removeAt(i);
  next.insert(j, id);
  return next;
}

/// [items] (Home shelves) sorted by [order] (row ids as Customize shows them); unknown ids go last, in place.
List<T> sortByOrder<T>(List<T> items, String Function(T) id, List<String> order) {
  final rank = {for (var i = 0; i < order.length; i++) order[i]: i};
  final indexed = [for (var i = 0; i < items.length; i++) (i, items[i])];
  indexed.sort((a, b) {
    final c = (rank[id(a.$2)] ?? 1 << 20).compareTo(rank[id(b.$2)] ?? 1 << 20);
    return c != 0 ? c : a.$1.compareTo(b.$1); // stable
  });
  return [for (final x in indexed) x.$2];
}

class ViewPrefs {
  ViewPrefs._();

  static const _homeKey = 'home:hidden';
  static const _liveKey = 'live:hidden-cats';

  static ValueNotifier<Set<String>>? _home, _live;

  /// Home row ids the user switched off ('hero', 'live-matches', 'continue', 'hindi', …)
  static ValueNotifier<Set<String>> get homeHidden => _home ??= ValueNotifier((Engine.prefs.getStringList(_homeKey) ?? const <String>[]).toSet());

  /// Live TV categories the user switched off ('Sports', 'News', …)
  static ValueNotifier<Set<String>> get liveHidden => _live ??= ValueNotifier(currentHidden(Engine.prefs.getStringList(_liveKey) ?? const <String>[]));

  static const _orderKey = 'home:order';
  static ValueNotifier<List<String>>? _order;

  /// Home row ids in the order the user wants them (empty = Janala's default order).
  /// Home rows that have something in them right now (set by Home). Customize uses it to say why a row that is
  /// switched on still isn't on Home ("empty for now"). null until Home has been built once.
  static final ValueNotifier<Set<String>?> homeFilled = ValueNotifier(null);
  static void reportHomeFilled(Set<String> ids) {
    final old = homeFilled.value;
    if (old != null && old.length == ids.length && old.containsAll(ids)) return;
    homeFilled.value = ids;
  }

  static ValueNotifier<List<String>> get homeOrder => _order ??= ValueNotifier(Engine.prefs.getStringList(_orderKey) ?? const <String>[]);

  /// [ids] (default order) sorted by the user's order. Rows the user never moved keep their default place
  /// relative to their neighbours, so new rows added in an update still show up.
  static List<String> orderedIds(List<String> ids) => applyOrder(ids, homeOrder.value);

  /// Moves [id] by [delta] places (-1 = up, +1 = down) inside [current] (the list as the user sees it now).
  static void moveHome(List<String> current, String id, int delta) {
    final next = moveInList(current, id, delta);
    if (next == null) return;
    homeOrder.value = next;
    Engine.prefs.setStringList(_orderKey, next);
  }

  /// the whole order at once (after a drag and drop)
  static void setHomeOrder(List<String> ids) {
    homeOrder.value = List.unmodifiable(ids);
    Engine.prefs.setStringList(_orderKey, ids);
  }

  static void resetHomeOrder() {
    homeOrder.value = const [];
    Engine.prefs.remove(_orderKey);
  }

  /// the one-time copy from a linked device (device sync); a part left out stays as it is
  static void copyLayout({List<String>? home, List<String>? live, List<String>? order}) {
    if (home != null) {
      homeHidden.value = home.toSet();
      Engine.prefs.setStringList(_homeKey, home);
    }
    if (live != null) {
      liveHidden.value = currentHidden(live);
      Engine.prefs.setStringList(_liveKey, liveHidden.value.toList());
    }
    if (order != null) setHomeOrder(order);
  }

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

  /// channels without the categories the user hid; a favourite (♥) stays
  static List<Channel> liveChannels(List<Channel> all) {
    final h = liveHidden.value;
    if (h.isEmpty) return all;
    final favs = Engine.liveFavs();
    return all.where((c) => !isLiveHidden(liveInfo(c).cats, h) || favs.contains(liveKey(c))).toList();
  }
}
