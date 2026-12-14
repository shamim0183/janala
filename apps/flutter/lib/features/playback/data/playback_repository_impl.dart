/// Data implementation of [PlaybackRepository] backed by [Progress] and [MyLists].
library;

import 'dart:async';

import '../../../engine/engine.dart';
import '../../../ui/app.dart';
import '../domain/playback_entities.dart';
import '../domain/playback_repository.dart';

class PlaybackRepositoryImpl implements PlaybackRepository {
  @override
  PlaybackViewState currentSnapshot() => PlaybackViewState(
        continueKeys: Progress.continueKeys(),
        watchLaterKeys: MyLists.keys('later'),
        favouriteKeys: MyLists.keys('fav'),
      );

  @override
  Stream<PlaybackViewState> watchState() {
    late StreamController<PlaybackViewState> ctrl;
    void emit() {
      if (!ctrl.isClosed) ctrl.add(currentSnapshot());
    }

    ctrl = StreamController<PlaybackViewState>.broadcast(
      onListen: () {
        emit();
        Engine.listsChanged.addListener(emit);
      },
      onCancel: () {
        Engine.listsChanged.removeListener(emit);
      },
    );
    return ctrl.stream;
  }

  @override
  void toggleWatchLater(String titleKey) => MyLists.toggle('later', titleKey);

  @override
  void toggleFavourite(String titleKey) => MyLists.toggle('fav', titleKey);

  @override
  void forgetContinue(String titleKey) => Progress.forget(titleKey);
}
