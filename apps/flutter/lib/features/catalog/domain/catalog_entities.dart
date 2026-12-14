/// Pure Dart domain entities for BDIX Server Catalog & Discovery.
library;

import '../../../core/catalog.dart';
import '../../../core/types.dart';

class CatalogViewState {
  const CatalogViewState({
    this.titles = const [],
    this.servers = const [],
    this.scanning = false,
    this.status = '',
  });

  final List<Title> titles;
  final List<ServerEntry> servers;
  final bool scanning;
  final String status;

  int get onlineServerCount => servers.where((s) => s.enabled && s.reachable == true).length;

  CatalogViewState copyWith({
    List<Title>? titles,
    List<ServerEntry>? servers,
    bool? scanning,
    String? status,
  }) =>
      CatalogViewState(
        titles: titles ?? this.titles,
        servers: servers ?? this.servers,
        scanning: scanning ?? this.scanning,
        status: status ?? this.status,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CatalogViewState &&
          identical(titles, other.titles) &&
          identical(servers, other.servers) &&
          scanning == other.scanning &&
          status == other.status;

  @override
  int get hashCode => Object.hash(identityHashCode(titles), identityHashCode(servers), scanning, status);
}
