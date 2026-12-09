/// Riverpod 3 providers & controller for Voluntary bKash Supporter & Theme Previews.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/supporter_repository_impl.dart';
import '../../domain/supporter_entities.dart';
import '../../domain/supporter_repository.dart';

final supporterRepositoryProvider = Provider<SupporterRepository>((ref) => SupporterRepositoryImpl());

final supporterControllerProvider = NotifierProvider<SupporterController, SupporterViewState>(SupporterController.new);

class SupporterController extends Notifier<SupporterViewState> {
  StreamSubscription<SupporterViewState>? _sub;

  SupporterRepository get _repo => ref.read(supporterRepositoryProvider);

  @override
  SupporterViewState build() {
    _sub?.cancel();
    _sub = _repo.watchState().listen((next) {
      state = next.copyWith(busy: state.busy);
    });
    ref.onDispose(() => _sub?.cancel());
    return _repo.currentSnapshot();
  }

  Future<void> refresh({bool force = false}) => _repo.refreshSupportInfo(force: force);

  Future<SupportSubmitOutcome> submitTrxId({
    required String trxId,
    String amount = '',
    String wallName = '',
  }) async {
    state = state.copyWith(busy: true);
    try {
      return await _repo.submitTrxId(trxId: trxId, amount: amount, wallName: wallName);
    } finally {
      state = _repo.currentSnapshot().copyWith(busy: false);
    }
  }

  void selectTheme(String themeId) => _repo.applyTheme(themeId);

  void previewTheme(String themeId, {int seconds = 15}) =>
      _repo.startLivePreview(themeId, seconds: seconds);

  void stopPreview() => _repo.stopLivePreview();
}
