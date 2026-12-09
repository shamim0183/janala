/// Riverpod 3 providers & controller for Continue Watching, Watchlist & Favourites.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/playback_repository_impl.dart';
import '../../domain/playback_entities.dart';
import '../../domain/playback_repository.dart';

final playbackRepositoryProvider = Provider<PlaybackRepository>((ref) => PlaybackRepositoryImpl());

final playbackControllerProvider = NotifierProvider<PlaybackController, PlaybackViewState>(PlaybackController.new);

class PlaybackController extends Notifier<PlaybackViewState> {
  StreamSubscription<PlaybackViewState>? _sub;

  PlaybackRepository get _repo => ref.read(playbackRepositoryProvider);

  @override
  PlaybackViewState build() {
    _sub?.cancel();
    _sub = _repo.watchState().listen((next) {
      state = next;
    });
    ref.onDispose(() => _sub?.cancel());
    return _repo.currentSnapshot();
  }

  void toggleWatchLater(String titleKey) {
    _repo.toggleWatchLater(titleKey);
    state = _repo.currentSnapshot();
  }

  void toggleFavourite(String titleKey) {
    _repo.toggleFavourite(titleKey);
    state = _repo.currentSnapshot();
  }

  void forgetContinue(String titleKey) {
    _repo.forgetContinue(titleKey);
    state = _repo.currentSnapshot();
  }
}
