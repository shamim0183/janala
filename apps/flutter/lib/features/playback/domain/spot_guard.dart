/// Keeps the place in a video while the phone is locked or another app is in front.
///
/// Android takes the picture's surface away then and gives a new one on return. The video library (media_kit) answers
/// both with a jump to 0:00, so a film started over after unlocking. This tells such a jump from a normal one.
/// Times are in ms, given by the caller.
class SpotGuard {
  /// the new surface can come a few seconds after the app is back
  static const settleMs = 6000;

  bool _away = false;
  int? _backAt;
  int? _askedAt;
  Duration _last = Duration.zero;

  /// the player stands at the wrong place and is on its way back to [spot]
  bool lost = false;

  /// another video starts: its 0:00 is right
  void reset() {
    _last = Duration.zero;
    lost = false;
    _askedAt = null;
  }

  void hidden() => _away = true;

  void shown(int now) {
    _away = false;
    _backAt = now;
  }

  /// the player reports [p]. true = not a real position (the jump to the start): ignore it and go back to [spot]
  bool jumped(Duration p, int now) {
    final b = _backAt;
    final guarding = _away || (b != null && now - b < settleMs);
    if (guarding && p < const Duration(milliseconds: 1500) && _last > const Duration(seconds: 5)) return lost = true;
    _last = p;
    return lost = false;
  }

  Duration get spot => _last;

  /// ask the player to go back at most once a second (it repeats 0:00 until the seek is done)
  bool ask(int now) {
    final a = _askedAt;
    if (a != null && now - a < 1000) return false;
    _askedAt = now;
    return true;
  }
}
