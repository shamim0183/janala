/// Pure Dart repository contract for Continue Watching, Watchlist & Favourites.
library;

import 'playback_entities.dart';

abstract interface class PlaybackRepository {
  PlaybackViewState currentSnapshot();
  Stream<PlaybackViewState> watchState();
  void toggleWatchLater(String titleKey);
  void toggleFavourite(String titleKey);
  void forgetContinue(String titleKey);
}
