/// Riverpod 3 providers & controller for Live TV channels and exclusive live-match resolution.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/types.dart';
import '../screens/football_screen.dart';
import '../../data/live_tv_repository_impl.dart';
import '../../domain/live_tv_repository.dart';

class LiveTvViewState {
  const LiveTvViewState({
    this.channels = const [],
    this.activeMatchChannels = const {},
    this.probing = false,
  });

  final List<Channel> channels;
  final Map<String, Channel?> activeMatchChannels;
  final bool probing;

  LiveTvViewState copyWith({
    List<Channel>? channels,
    Map<String, Channel?>? activeMatchChannels,
    bool? probing,
  }) =>
      LiveTvViewState(
        channels: channels ?? this.channels,
        activeMatchChannels: activeMatchChannels ?? this.activeMatchChannels,
        probing: probing ?? this.probing,
      );
}

final liveTvRepositoryProvider = Provider<LiveTvRepository>((ref) => LiveTvRepositoryImpl());

final liveTvControllerProvider = NotifierProvider<LiveTvController, LiveTvViewState>(LiveTvController.new);

class LiveTvController extends Notifier<LiveTvViewState> {
  StreamSubscription<List<Channel>>? _sub;

  LiveTvRepository get _repo => ref.read(liveTvRepositoryProvider);

  @override
  LiveTvViewState build() {
    _sub?.cancel();
    _sub = _repo.watchChannels().listen((chans) {
      state = state.copyWith(channels: chans);
    });
    ref.onDispose(() => _sub?.cancel());
    return LiveTvViewState(channels: _repo.currentChannels());
  }

  Future<Map<String, Channel?>> resolveForLiveMatches(List<FbMatch> liveMatches) async {
    final chans = state.channels.isNotEmpty ? state.channels : _repo.currentChannels();
    if (liveMatches.isEmpty || chans.isEmpty) return const {};
    state = state.copyWith(probing: true);
    try {
      final assigned = await _repo.resolveExclusiveActiveChannels(liveMatches, chans);
      state = state.copyWith(
        activeMatchChannels: {...state.activeMatchChannels, ...assigned},
        probing: false,
      );
      return assigned;
    } catch (_) {
      state = state.copyWith(probing: false);
      return const {};
    }
  }
}
