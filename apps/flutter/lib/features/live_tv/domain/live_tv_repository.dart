/// Domain contract for Live TV channels & exclusive live-match channel resolution.
library;

import '../../../core/types.dart';
import '../../../ui/football.dart';

abstract interface class LiveTvRepository {
  List<Channel> currentChannels();
  Stream<List<Channel>> watchChannels();
  Future<Map<String, Channel?>> resolveExclusiveActiveChannels(List<FbMatch> liveMatches, List<Channel> all);
}
