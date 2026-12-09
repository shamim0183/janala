/// Data implementation of [SupporterRepository] backed by [SyncEngine] and [AppTheme].
library;

import 'dart:async';

import '../../../engine/sync.dart';
import '../../../ui/app.dart';
import '../domain/supporter_entities.dart';
import '../domain/supporter_repository.dart';

class SupporterRepositoryImpl implements SupporterRepository {
  @override
  SupporterViewState currentSnapshot() {
    final info = SyncEngine.supportInfo.value;
    return SupporterViewState(
      isSupporter: SyncEngine.isSupporterActive,
      themeId: AppTheme.current.value,
      previewSecondsLeft: AppTheme.previewLeft.value,
      bkashNumber: info?.bkash ?? '',
      hasQr: info?.hasQr ?? false,
      hasPendingRequest: SyncEngine.pendingRequest.value,
    );
  }

  @override
  Stream<SupporterViewState> watchState() {
    late StreamController<SupporterViewState> ctrl;
    void emit() {
      if (!ctrl.isClosed) ctrl.add(currentSnapshot());
    }

    ctrl = StreamController<SupporterViewState>.broadcast(
      onListen: () {
        emit();
        SyncEngine.supporter.addListener(emit);
        SyncEngine.supportInfo.addListener(emit);
        SyncEngine.pendingRequest.addListener(emit);
        AppTheme.current.addListener(emit);
        AppTheme.previewLeft.addListener(emit);
      },
      onCancel: () {
        SyncEngine.supporter.removeListener(emit);
        SyncEngine.supportInfo.removeListener(emit);
        SyncEngine.pendingRequest.removeListener(emit);
        AppTheme.current.removeListener(emit);
        AppTheme.previewLeft.removeListener(emit);
      },
    );
    return ctrl.stream;
  }

  @override
  Future<void> refreshSupportInfo({bool force = false}) async {
    await SyncEngine.fetchSupportInfo(force: force);
  }

  @override
  Future<SupportSubmitOutcome> submitTrxId({
    required String trxId,
    String amount = '',
    String wallName = '',
  }) async {
    final (ok, msg) = await SyncEngine.submitSupportRequest(
      method: 'bkash',
      trxId: trxId,
      amount: amount,
      wallName: wallName,
    );
    return SupportSubmitOutcome(ok: ok, message: msg);
  }

  @override
  void applyTheme(String themeId) => AppTheme.setTheme(themeId);

  @override
  void startLivePreview(String themeId, {int seconds = 15}) =>
      AppTheme.startPreview(themeId, seconds: seconds);

  @override
  void stopLivePreview() => AppTheme.stopPreview();
}
