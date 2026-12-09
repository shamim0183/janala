/// Pure Dart repository contract for Wi-Fi Hub Share.
library;

import 'wifi_hub_entities.dart';

abstract interface class WifiHubRepository {
  WifiHubViewState currentSnapshot();
  Stream<WifiHubViewState> watchState();
  Future<bool> start();
  Future<void> stop();
}
