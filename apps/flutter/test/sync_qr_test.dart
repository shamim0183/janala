import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/sync.dart';
import 'package:janala_next/features/sync/domain/sync_entities.dart';
import 'package:janala_next/features/sync/domain/sync_repository.dart';
import 'package:janala_next/features/sync/presentation/providers/sync_providers.dart';
import 'package:janala_next/ui/app.dart';
import 'package:janala_next/features/sync/presentation/widgets/qr_widget.dart';

class _FakeSyncRepository implements SyncRepository {
  SyncViewState _state = const SyncViewState();
  final _ctrl = StreamController<SyncViewState>.broadcast();

  void _emit(SyncViewState next) {
    _state = next;
    _ctrl.add(next);
  }

  @override
  SyncViewState currentSnapshot() => _state;

  @override
  Stream<SyncViewState> watchState() => _ctrl.stream;

  @override
  Future<String> ensureRoom() async {
    _emit(_state.copyWith(roomKey: 'AbCdEfGhJkLmNpQrStUvWx23', paired: true));
    return _state.roomKey!;
  }

  @override
  Future<String?> createPairPin({bool refresh = false}) async {
    final pin = refresh ? '9142' : '4829';
    _emit(_state.copyWith(pairPin: pin));
    return pin;
  }

  @override
  Future<void> pull({bool force = false}) async {}

  @override
  Future<bool> pushNow() async => _state.paired;

  @override
  Future<PairOutcome> pairWithInput(String rawInput) async {
    if (rawInput.trim() != '4829') {
      return const PairOutcome(ok: false, message: 'Invalid code');
    }
    _emit(_state.copyWith(roomKey: 'AbCdEfGhJkLmNpQrStUvWx23', paired: true));
    return const PairOutcome(ok: true, message: 'Device linked! Watchlist synced ✓');
  }

  @override
  Future<void> unlink() async {
    _emit(const SyncViewState());
  }
}

void main() {
  test('pure-Dart QR encoder generates valid ISO/IEC 18004 matrix for pairing payload', () {
    final payload = SyncEngine.qrPayloadFor('AbCdEfGhJkLmNpQrStUvWx23');
    expect(payload, 'janala://pair?k=AbCdEfGhJkLmNpQrStUvWx23');
    final m = encodeQrMatrix(payload);
    // 40 UTF-8 bytes fits Version 3-M (29x29 modules)
    expect(m.length, 29);
    expect(m.every((row) => row.length == 29), isTrue);
    // Top-left 7x7 finder outer border must be dark
    for (var i = 0; i < 7; i++) {
      expect(m[0][i], isTrue);
      expect(m[6][i], isTrue);
      expect(m[i][0], isTrue);
      expect(m[i][6], isTrue);
    }
    // Center 3x3 finder core must be dark
    expect(m[3][3], isTrue);
  });

  test('SyncEngine key parser handles QR deep link, formatted backup code, and raw key', () {
    const raw = 'AbCdEfGhJkLmNpQrStUvWx23';
    expect(SyncEngine.parseInputKey('janala://pair?k=$raw'), raw);
    expect(SyncEngine.parseInputKey('https://janala.janala-bd.workers.dev/pair#$raw'), raw);
    expect(SyncEngine.parseInputKey(SyncEngine.formatCode(raw)), raw);
    expect(SyncEngine.parseInputKey('short'), isNull);
  });

  test('Progress.keyFor matches Normal Janala cross-app format', () {
    expect(Progress.keyFor('movie:inception:2010'), 'movie:inception:2010|movie');
    expect(Progress.keyFor('series:dark:2017', season: 1, episode: 3), 'series:dark:2017|1x3');
  });

  test('AppTheme live preview temporarily applies locked theme and reverts cleanly', () {
    expect(AppTheme.current.value, 'red');
    expect(AppTheme.isPreviewing, isFalse);
    AppTheme.startPreview('emerald', seconds: 15);
    expect(AppTheme.current.value, 'emerald');
    expect(AppTheme.savedId, 'red');
    expect(AppTheme.previewLeft.value, 15);
    expect(AppTheme.isPreviewing, isTrue);
    AppTheme.stopPreview();
    expect(AppTheme.current.value, 'red');
    expect(AppTheme.previewLeft.value, 0);
    expect(AppTheme.isPreviewing, isFalse);
  });

  test('Riverpod SyncController orchestrates pairing, pin refresh, and unlink cleanly', () async {
    final container = ProviderContainer(
      overrides: [syncRepositoryProvider.overrideWithValue(_FakeSyncRepository())],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(syncControllerProvider.notifier);
    await ctrl.initRoom(autoCreate: true);
    await Future<void>.delayed(Duration.zero);

    expect(container.read(syncControllerProvider).paired, isTrue);
    expect(container.read(syncControllerProvider).pairPin, '4829');

    await ctrl.refreshPin();
    expect(container.read(syncControllerProvider).pairPin, '9142');

    await ctrl.unlink();
    expect(container.read(syncControllerProvider).paired, isFalse);
    expect(container.read(syncControllerProvider).roomKey, isNull);

    final bad = await ctrl.pair('0000');
    expect(bad.ok, isFalse);

    final good = await ctrl.pair('4829');
    expect(good.ok, isTrue);
    expect(container.read(syncControllerProvider).paired, isTrue);
  });
}
