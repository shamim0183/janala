/// Domain repository contract for cross-device sync and pairing.
library;

import 'sync_entities.dart';

abstract interface class SyncRepository {
  SyncViewState currentSnapshot();
  Stream<SyncViewState> watchState();
  Future<String> ensureRoom();
  Future<String?> createPairPin({bool refresh = false});
  Future<void> pull({bool force = false});
  Future<bool> pushNow();
  Future<PairOutcome> pairWithInput(String rawInput);
  Future<void> unlink();
}
