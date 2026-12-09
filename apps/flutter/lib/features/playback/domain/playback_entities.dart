/// Pure Dart domain entities for Continue Watching, Watchlist & Favourites.
library;

class PlaybackViewState {
  const PlaybackViewState({
    this.continueKeys = const [],
    this.watchLaterKeys = const [],
    this.favouriteKeys = const [],
  });

  final List<String> continueKeys;
  final List<String> watchLaterKeys;
  final List<String> favouriteKeys;

  bool isInWatchLater(String key) => watchLaterKeys.contains(key);
  bool isFavourite(String key) => favouriteKeys.contains(key);
}
