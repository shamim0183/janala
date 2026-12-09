/// Riverpod 3 providers & controller for Wi-Fi Hub Share.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/wifi_hub_repository_impl.dart';
import '../../domain/wifi_hub_entities.dart';
import '../../domain/wifi_hub_repository.dart';

final wifiHubRepositoryProvider = Provider<WifiHubRepository>((ref) => WifiHubRepositoryImpl());

final wifiHubControllerProvider = NotifierProvider<WifiHubController, WifiHubViewState>(WifiHubController.new);

class WifiHubController extends Notifier<WifiHubViewState> {
  StreamSubscription<WifiHubViewState>? _sub;

  WifiHubRepository get _repo => ref.read(wifiHubRepositoryProvider);

  @override
  WifiHubViewState build() {
    _sub?.cancel();
    _sub = _repo.watchState().listen((next) {
      state = next.copyWith(busy: state.busy);
    });
    ref.onDispose(() => _sub?.cancel());
    return _repo.currentSnapshot();
  }

  Future<bool> toggle() async {
    state = state.copyWith(busy: true);
    try {
      if (state.running) {
        await _repo.stop();
        return false;
      }
      return await _repo.start();
    } finally {
      state = _repo.currentSnapshot().copyWith(busy: false);
    }
  }
}
