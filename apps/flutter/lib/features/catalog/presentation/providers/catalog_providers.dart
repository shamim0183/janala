/// Riverpod 3 providers & controller for BDIX Server Catalog & Discovery.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/types.dart';
import '../../data/catalog_repository_impl.dart';
import '../../domain/catalog_entities.dart';
import '../../domain/catalog_repository.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) => CatalogRepositoryImpl());

final catalogControllerProvider = NotifierProvider<CatalogController, CatalogViewState>(CatalogController.new);

class CatalogController extends Notifier<CatalogViewState> {
  StreamSubscription<CatalogViewState>? _sub;

  CatalogRepository get _repo => ref.read(catalogRepositoryProvider);

  @override
  CatalogViewState build() {
    _sub?.cancel();
    _sub = _repo.watchState().listen((next) {
      state = next;
    });
    ref.onDispose(() => _sub?.cancel());
    return _repo.currentSnapshot();
  }

  Future<void> refresh({bool force = false}) => _repo.refresh(force: force);

  Future<String?> addServer(String input, {required String Function(String en, String bn) t}) async {
    final err = await _repo.addServer(input, t: t);
    state = _repo.currentSnapshot();
    return err;
  }

  Future<void> setServerEnabled(ServerEntry server, bool enabled) async {
    await _repo.setServerEnabled(server, enabled);
    state = _repo.currentSnapshot();
  }

  void stopScan() => _repo.stopScan();
}
