/// Pure Dart repository contract for Voluntary bKash Supporter & Theme management.
library;

import 'supporter_entities.dart';

abstract interface class SupporterRepository {
  SupporterViewState currentSnapshot();
  Stream<SupporterViewState> watchState();
  Future<void> refreshSupportInfo({bool force = false});
  Future<SupportSubmitOutcome> submitTrxId({
    required String trxId,
    String amount = '',
    String wallName = '',
  });
  void applyTheme(String themeId);
  void startLivePreview(String themeId, {int seconds = 15});
  void stopLivePreview();
}
