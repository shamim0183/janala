/// Data implementation of [CatalogRepository] backed by [Engine].
library;

import 'dart:async';

import '../../../core/types.dart';
import '../../../engine/engine.dart';
import '../domain/catalog_entities.dart';
import '../domain/catalog_repository.dart';

class CatalogRepositoryImpl implements CatalogRepository {
  @override
  CatalogViewState currentSnapshot() => CatalogViewState(
        titles: Engine.catalog.value,
        servers: Engine.servers.value,
        scanning: Engine.status.value.busy,
        status: Engine.status.value.phase,
      );

  @override
  Stream<CatalogViewState> watchState() {
    late StreamController<CatalogViewState> ctrl;
    void emit() {
      if (!ctrl.isClosed) ctrl.add(currentSnapshot());
    }

    ctrl = StreamController<CatalogViewState>.broadcast(
      onListen: () {
        emit();
        Engine.catalog.addListener(emit);
        Engine.servers.addListener(emit);
        Engine.status.addListener(emit);
      },
      onCancel: () {
        Engine.catalog.removeListener(emit);
        Engine.servers.removeListener(emit);
        Engine.status.removeListener(emit);
      },
    );
    return ctrl.stream;
  }

  @override
  Future<void> refresh({bool force = false}) => Engine.start(force: force);

  @override
  Future<String?> addServer(String input, {required String Function(String en, String bn) t}) =>
      Engine.addServer(input, t: t);

  @override
  Future<void> setServerEnabled(ServerEntry server, bool enabled) => Engine.setEnabled(server, enabled);

  @override
  void stopScan() => Engine.stopScan();
}
