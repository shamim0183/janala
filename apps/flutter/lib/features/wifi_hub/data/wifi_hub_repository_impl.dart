/// Data implementation of [WifiHubRepository] backed by [WifiHub].
library;

import 'dart:async';

import '../../../engine/wifi_hub.dart';
import '../domain/wifi_hub_entities.dart';
import '../domain/wifi_hub_repository.dart';

class WifiHubRepositoryImpl implements WifiHubRepository {
  @override
  WifiHubViewState currentSnapshot() => WifiHubViewState(
        supported: WifiHub.supported,
        running: WifiHub.running.value,
        url: WifiHub.url.value,
        clients: WifiHub.clients.value,
        error: WifiHub.error.value,
      );

  @override
  Stream<WifiHubViewState> watchState() {
    late StreamController<WifiHubViewState> ctrl;
    void emit() {
      if (!ctrl.isClosed) ctrl.add(currentSnapshot());
    }

    ctrl = StreamController<WifiHubViewState>.broadcast(
      onListen: () {
        emit();
        WifiHub.running.addListener(emit);
        WifiHub.url.addListener(emit);
        WifiHub.clients.addListener(emit);
        WifiHub.error.addListener(emit);
      },
      onCancel: () {
        WifiHub.running.removeListener(emit);
        WifiHub.url.removeListener(emit);
        WifiHub.clients.removeListener(emit);
        WifiHub.error.removeListener(emit);
      },
    );
    return ctrl.stream;
  }

  @override
  Future<bool> start() => WifiHub.start();

  @override
  Future<void> stop() => WifiHub.stop();
}
