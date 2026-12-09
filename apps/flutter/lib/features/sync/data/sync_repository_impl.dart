/// Data-layer SyncRepository implementation backed by SyncEngine.
library;

import 'dart:async';

import '../../../engine/sync.dart';
import '../domain/sync_entities.dart';
import '../domain/sync_repository.dart';

class SyncRepositoryImpl implements SyncRepository {
  @override
  SyncViewState currentSnapshot() => SyncViewState(
        roomKey: SyncEngine.syncKey,
        paired: SyncEngine.paired.value,
        syncing: SyncEngine.syncing.value,
        pairPin: SyncEngine.pairPin.value,
        devices: SyncEngine.devices.value,
      );

  @override
  Stream<SyncViewState> watchState() {
    late final StreamController<SyncViewState> ctrl;
    void emit() {
      if (!ctrl.isClosed) ctrl.add(currentSnapshot());
    }

    ctrl = StreamController<SyncViewState>.broadcast(
      onListen: () {
        SyncEngine.paired.addListener(emit);
        SyncEngine.syncing.addListener(emit);
        SyncEngine.devices.addListener(emit);
        SyncEngine.pairPin.addListener(emit);
      },
      onCancel: () {
        SyncEngine.paired.removeListener(emit);
        SyncEngine.syncing.removeListener(emit);
        SyncEngine.devices.removeListener(emit);
        SyncEngine.pairPin.removeListener(emit);
      },
    );
    return ctrl.stream;
  }

  @override
  Future<String> ensureRoom() => SyncEngine.ensureRoom();

  @override
  Future<String?> createPairPin({bool refresh = false}) =>
      SyncEngine.createPairPin(refresh: refresh);

  @override
  Future<void> pull({bool force = false}) => SyncEngine.pull(force: force);

  @override
  Future<bool> pushNow() => SyncEngine.pushNow();

  @override
  Future<PairOutcome> pairWithInput(String rawInput) async {
    final (ok, msg) = await SyncEngine.pairWithInputResult(rawInput);
    return PairOutcome(ok: ok, message: msg);
  }

  @override
  Future<void> unlink() => SyncEngine.unlink();
}
