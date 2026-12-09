/// Pure Dart repository contract for BDIX Server Catalog & Manual Server Addition.
library;

import '../../../core/types.dart';
import 'catalog_entities.dart';

abstract interface class CatalogRepository {
  CatalogViewState currentSnapshot();
  Stream<CatalogViewState> watchState();
  Future<void> refresh({bool force = false});
  Future<String?> addServer(String input, {required String Function(String en, String bn) t});
  Future<void> setServerEnabled(ServerEntry server, bool enabled);
  void stopScan();
}
