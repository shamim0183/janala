/// Coalesce bursts of "something changed" into a few UI updates.
library;

import 'dart:async';

/// Runs [action] at most once per [gap] (first call after a quiet spell runs on the next tick).
/// Calls while a run is still busy (e.g. a catalog merge in a background isolate) are folded into
/// ONE more run after it ends, so a scan streaming thousands of titles never queues up rebuilds.
class Coalescer {
  Coalescer(this.action, {required this.gap});

  final FutureOr<void> Function() action;

  /// asked fresh before each run, so it can grow with the catalog size
  final Duration Function() gap;

  Timer? _timer;
  bool _running = false, _dirty = false;
  DateTime? _last;

  bool get pending => _timer != null || _running;

  void poke() {
    if (_running) {
      _dirty = true;
      return;
    }
    if (_timer != null) return;
    final g = gap();
    final since = _last == null ? g : DateTime.now().difference(_last!);
    _timer = Timer(since >= g ? Duration.zero : g - since, _fire);
  }

  Future<void> _fire() async {
    _timer = null;
    _running = true;
    _last = DateTime.now();
    try {
      await action();
    } catch (_) {
      // one failed rebuild must never stop the next ones
    } finally {
      _running = false;
      if (_dirty) {
        _dirty = false;
        poke();
      }
    }
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _dirty = false;
  }
}
