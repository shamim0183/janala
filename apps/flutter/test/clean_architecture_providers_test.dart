import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/features/catalog/domain/catalog_entities.dart';
import 'package:janala_next/features/catalog/domain/catalog_repository.dart';
import 'package:janala_next/features/catalog/presentation/providers/catalog_providers.dart';
import 'package:janala_next/features/live_tv/domain/live_tv_repository.dart';
import 'package:janala_next/features/live_tv/presentation/providers/live_tv_providers.dart';
import 'package:janala_next/features/playback/domain/playback_entities.dart';
import 'package:janala_next/features/playback/domain/playback_repository.dart';
import 'package:janala_next/features/playback/presentation/providers/playback_providers.dart';
import 'package:janala_next/features/supporter/domain/supporter_entities.dart';
import 'package:janala_next/features/supporter/domain/supporter_repository.dart';
import 'package:janala_next/features/supporter/presentation/providers/supporter_providers.dart';
import 'package:janala_next/features/wifi_hub/domain/wifi_hub_entities.dart';
import 'package:janala_next/features/wifi_hub/domain/wifi_hub_repository.dart';
import 'package:janala_next/features/wifi_hub/presentation/providers/wifi_hub_providers.dart';
import 'package:janala_next/features/live_tv/presentation/screens/football_screen.dart';

class _FakeSupporterRepo implements SupporterRepository {
  var _state = const SupporterViewState(bkashNumber: '01838326265');
  final _ctrl = StreamController<SupporterViewState>.broadcast();

  @override
  SupporterViewState currentSnapshot() => _state;

  @override
  Stream<SupporterViewState> watchState() => _ctrl.stream;

  @override
  Future<void> refreshSupportInfo({bool force = false}) async {}

  @override
  Future<SupportSubmitOutcome> submitTrxId({required String trxId, String amount = '', String wallName = ''}) async {
    _state = _state.copyWith(hasPendingRequest: true);
    _ctrl.add(_state);
    return const SupportSubmitOutcome(ok: true, message: 'Submitted');
  }

  @override
  void applyTheme(String themeId) {
    _state = _state.copyWith(themeId: themeId);
    _ctrl.add(_state);
  }

  @override
  void startLivePreview(String themeId, {int seconds = 15}) {
    _state = _state.copyWith(themeId: themeId, previewSecondsLeft: seconds);
    _ctrl.add(_state);
  }

  @override
  void stopLivePreview() {
    _state = _state.copyWith(themeId: 'red', previewSecondsLeft: 0);
    _ctrl.add(_state);
  }
}

class _FakePlaybackRepo implements PlaybackRepository {
  final _later = <String>[];
  final _fav = <String>[];
  final _cont = <String>['t:inception:2010'];
  final _ctrl = StreamController<PlaybackViewState>.broadcast();

  @override
  PlaybackViewState currentSnapshot() => PlaybackViewState(
        continueKeys: List.unmodifiable(_cont),
        watchLaterKeys: List.unmodifiable(_later),
        favouriteKeys: List.unmodifiable(_fav),
      );

  @override
  Stream<PlaybackViewState> watchState() => _ctrl.stream;

  @override
  void toggleWatchLater(String titleKey) {
    _later.contains(titleKey) ? _later.remove(titleKey) : _later.insert(0, titleKey);
    _ctrl.add(currentSnapshot());
  }

  @override
  void toggleFavourite(String titleKey) {
    _fav.contains(titleKey) ? _fav.remove(titleKey) : _fav.insert(0, titleKey);
    _ctrl.add(currentSnapshot());
  }

  @override
  void forgetContinue(String titleKey) {
    _cont.remove(titleKey);
    _ctrl.add(currentSnapshot());
  }
}

class _FakeWifiHubRepo implements WifiHubRepository {
  var _state = const WifiHubViewState();
  final _ctrl = StreamController<WifiHubViewState>.broadcast();

  @override
  WifiHubViewState currentSnapshot() => _state;

  @override
  Stream<WifiHubViewState> watchState() => _ctrl.stream;

  @override
  Future<bool> start() async {
    _state = _state.copyWith(running: true, url: 'http://192.168.0.10:8765');
    _ctrl.add(_state);
    return true;
  }

  @override
  Future<void> stop() async {
    _state = _state.copyWith(running: false, url: '');
    _ctrl.add(_state);
  }
}

class _FakeCatalogRepo implements CatalogRepository {
  var _state = CatalogViewState(
    servers: [
      ServerEntry(id: 's1', name: 'DhakaFlix', url: 'http://172.16.50.4/', kind: 'h5ai', enabled: true, reachable: true),
    ],
  );
  final _ctrl = StreamController<CatalogViewState>.broadcast();

  @override
  CatalogViewState currentSnapshot() => _state;

  @override
  Stream<CatalogViewState> watchState() => _ctrl.stream;

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  Future<String?> addServer(String input, {required String Function(String en, String bn) t}) async {
    if (!input.startsWith('http://')) return t('Invalid URL', 'ভুল লিংক');
    _state = _state.copyWith(
      servers: [..._state.servers, ServerEntry(id: 's2', name: 'Custom', url: input, kind: 'h5ai', enabled: true, reachable: true)],
    );
    _ctrl.add(_state);
    return null;
  }

  @override
  Future<void> setServerEnabled(ServerEntry server, bool enabled) async {}

  @override
  void stopScan() {}
}

class _FakeLiveTvRepo implements LiveTvRepository {
  final _chans = [
    Channel(id: 'ts', serverId: 's1', name: 'T-SPORTS-HD', url: 'http://172.20.5.50/tsports.m3u8', category: 'Sports'),
  ];

  @override
  List<Channel> currentChannels() => _chans;

  @override
  Stream<List<Channel>> watchChannels() => Stream.value(_chans);

  @override
  Future<Map<String, Channel?>> resolveExclusiveActiveChannels(List<FbMatch> liveMatches, List<Channel> all) async => {
        for (final m in liveMatches) m.id: m.league == 'BPL' ? _chans.first : null,
      };
}

void main() {
  test('Riverpod SupporterController manages live theme preview and bKash TrxID submission', () async {
    final container = ProviderContainer(overrides: [
      supporterRepositoryProvider.overrideWithValue(_FakeSupporterRepo()),
    ]);
    addTearDown(container.dispose);

    final ctrl = container.read(supporterControllerProvider.notifier);
    expect(container.read(supporterControllerProvider).bkashNumber, '01838326265');

    ctrl.previewTheme('gold', seconds: 15);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(supporterControllerProvider).isPreviewing, isTrue);
    expect(container.read(supporterControllerProvider).themeId, 'gold');

    final res = await ctrl.submitTrxId(trxId: '9K3L2M1N');
    expect(res.ok, isTrue);
    expect(container.read(supporterControllerProvider).hasPendingRequest, isTrue);
  });

  test('Riverpod PlaybackController toggles Watchlist, Favourites, and Continue Watching', () {
    final container = ProviderContainer(overrides: [
      playbackRepositoryProvider.overrideWithValue(_FakePlaybackRepo()),
    ]);
    addTearDown(container.dispose);

    final ctrl = container.read(playbackControllerProvider.notifier);
    ctrl.toggleWatchLater('t:dune:2021');
    expect(container.read(playbackControllerProvider).isInWatchLater('t:dune:2021'), isTrue);

    ctrl.toggleFavourite('t:dune:2021');
    expect(container.read(playbackControllerProvider).isFavourite('t:dune:2021'), isTrue);

    ctrl.forgetContinue('t:inception:2010');
    expect(container.read(playbackControllerProvider).continueKeys, isEmpty);
  });

  test('Riverpod WifiHubController toggles LAN server cleanly', () async {
    final container = ProviderContainer(overrides: [
      wifiHubRepositoryProvider.overrideWithValue(_FakeWifiHubRepo()),
    ]);
    addTearDown(container.dispose);

    final ctrl = container.read(wifiHubControllerProvider.notifier);
    expect(await ctrl.toggle(), isTrue);
    expect(container.read(wifiHubControllerProvider).running, isTrue);
    expect(await ctrl.toggle(), isFalse);
    expect(container.read(wifiHubControllerProvider).running, isFalse);
  });

  test('Riverpod CatalogController validates manual server additions and tracks online count', () async {
    final container = ProviderContainer(overrides: [
      catalogRepositoryProvider.overrideWithValue(_FakeCatalogRepo()),
    ]);
    addTearDown(container.dispose);

    final ctrl = container.read(catalogControllerProvider.notifier);
    expect(container.read(catalogControllerProvider).onlineServerCount, 1);

    final bad = await ctrl.addServer('bad-host', t: (en, _) => en);
    expect(bad, 'Invalid URL');

    final ok = await ctrl.addServer('http://10.16.100.244/', t: (en, _) => en);
    expect(ok, isNull);
    expect(container.read(catalogControllerProvider).onlineServerCount, 2);
  });

  test('Riverpod LiveTvController resolves exclusive active channels for live matches', () async {
    final container = ProviderContainer(overrides: [
      liveTvRepositoryProvider.overrideWithValue(_FakeLiveTvRepo()),
    ]);
    addTearDown(container.dispose);

    const bpl = FbMatch(
      id: 'm1',
      league: 'BPL',
      code: 'cricket',
      home: 'BAN',
      away: 'COM',
      homeLogo: '',
      awayLogo: '',
      homeScore: '102/2',
      awayScore: '',
      state: 'in',
      clock: 'LIVE',
      start: '',
    );
    final assigned = await container.read(liveTvControllerProvider.notifier).resolveForLiveMatches([bpl]);
    expect(assigned['m1']?.name, 'T-SPORTS-HD');
    expect(container.read(liveTvControllerProvider).activeMatchChannels['m1']?.id, 'ts');
  });
}
