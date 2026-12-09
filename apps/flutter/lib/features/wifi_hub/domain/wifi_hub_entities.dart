/// Pure Dart domain entities for Wi-Fi Hub Share (iPhone / iPad Safari LAN server).
library;

class WifiHubViewState {
  const WifiHubViewState({
    this.supported = true,
    this.running = false,
    this.url = '',
    this.clients = 0,
    this.error = '',
    this.busy = false,
  });

  final bool supported;
  final bool running;
  final String url;
  final int clients;
  final String error;
  final bool busy;

  WifiHubViewState copyWith({
    bool? supported,
    bool? running,
    String? url,
    int? clients,
    String? error,
    bool? busy,
  }) =>
      WifiHubViewState(
        supported: supported ?? this.supported,
        running: running ?? this.running,
        url: url ?? this.url,
        clients: clients ?? this.clients,
        error: error ?? this.error,
        busy: busy ?? this.busy,
      );
}
