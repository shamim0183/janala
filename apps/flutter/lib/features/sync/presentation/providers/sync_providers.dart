/// Riverpod 3 providers & controller for Cross-Device QR & 4-Digit Pairing.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/sync_repository_impl.dart';
import '../../domain/sync_entities.dart';
import '../../domain/sync_repository.dart';

final syncRepositoryProvider = Provider<SyncRepository>((ref) => SyncRepositoryImpl());

final syncControllerProvider = NotifierProvider<SyncController, SyncViewState>(SyncController.new);

class SyncController extends Notifier<SyncViewState> {
  StreamSubscription<SyncViewState>? _sub;

  SyncRepository get _repo => ref.read(syncRepositoryProvider);

  @override
  SyncViewState build() {
    _sub?.cancel();
    _sub = _repo.watchState().listen((next) {
      state = next.copyWith(busy: state.busy);
    });
    ref.onDispose(() => _sub?.cancel());
    return _repo.currentSnapshot();
  }

  Future<void> initRoom({required bool autoCreate}) async {
    final snap = _repo.currentSnapshot();
    if (snap.roomKey != null && snap.roomKey!.isNotEmpty) {
      unawaited(_repo.pull(force: true));
      unawaited(_repo.createPairPin());
    } else if (autoCreate) {
      await _repo.ensureRoom();
      unawaited(_repo.createPairPin());
    }
  }

  Future<void> generateQrAndCode() async {
    await _repo.ensureRoom();
    await _repo.createPairPin();
  }

  Future<void> refreshPin() async {
    await _repo.createPairPin(refresh: true);
  }

  Future<PairOutcome> pair(String rawInput) async {
    state = state.copyWith(busy: true);
    try {
      final res = await _repo.pairWithInput(rawInput);
      if (res.ok) unawaited(_repo.createPairPin());
      return res;
    } finally {
      state = _repo.currentSnapshot().copyWith(busy: false);
    }
  }

  Future<bool> syncNow() => _repo.pushNow();

  Future<void> unlink() async {
    await _repo.unlink();
    state = _repo.currentSnapshot().copyWith(clearRoomKey: true, busy: false);
  }
}
