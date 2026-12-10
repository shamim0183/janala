/// Data implementation of [LiveTvRepository] backed by [Engine] and [IspChannelProber].
library;

import 'dart:async';

import '../../../core/types.dart';
import '../../../engine/engine.dart';
import '../presentation/screens/football_screen.dart';
import '../domain/live_tv_repository.dart';
import 'isp_channel_prober.dart';

class LiveTvRepositoryImpl implements LiveTvRepository {
  @override
  List<Channel> currentChannels() => Engine.channels.value;

  @override
  Stream<List<Channel>> watchChannels() {
    late StreamController<List<Channel>> ctrl;
    void emit() {
      if (!ctrl.isClosed) ctrl.add(Engine.channels.value);
    }

    ctrl = StreamController<List<Channel>>.broadcast(
      onListen: () {
        emit();
        Engine.channels.addListener(emit);
      },
      onCancel: () {
        Engine.channels.removeListener(emit);
      },
    );
    return ctrl.stream;
  }

  @override
  Future<Map<String, Channel?>> resolveExclusiveActiveChannels(List<FbMatch> liveMatches, List<Channel> all) =>
      IspChannelProber.resolveExclusiveActiveChannels(liveMatches, all);
}
