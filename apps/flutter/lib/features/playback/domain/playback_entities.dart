/// Pure Dart domain entities for Continue Watching, Watchlist & Favourites.
library;

import 'package:flutter/foundation.dart';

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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlaybackViewState &&
          listEquals(continueKeys, other.continueKeys) &&
          listEquals(watchLaterKeys, other.watchLaterKeys) &&
          listEquals(favouriteKeys, other.favouriteKeys);

  @override
  int get hashCode => Object.hash(
        Object.hashAll(continueKeys),
        Object.hashAll(watchLaterKeys),
        Object.hashAll(favouriteKeys),
      );
}
