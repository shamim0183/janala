/// Domain entities for Cross-Device Sync & 4-Digit / QR Pairing.
library;

import 'package:flutter/foundation.dart';

import '../../../engine/sync.dart';

@immutable
class PairOutcome {
  const PairOutcome({required this.ok, required this.message});
  final bool ok;
  final String message;
}

@immutable
class SyncViewState {
  const SyncViewState({
    this.roomKey,
    this.paired = false,
    this.syncing = false,
    this.busy = false,
    this.pairPin = '',
    this.devices = const [],
  });

  final String? roomKey;
  final bool paired;
  final bool syncing;
  final bool busy;
  final String pairPin;
  final List<SyncDeviceInfo> devices;

  SyncViewState copyWith({
    String? roomKey,
    bool clearRoomKey = false,
    bool? paired,
    bool? syncing,
    bool? busy,
    String? pairPin,
    List<SyncDeviceInfo>? devices,
  }) =>
      SyncViewState(
        roomKey: clearRoomKey ? null : (roomKey ?? this.roomKey),
        paired: paired ?? this.paired,
        syncing: syncing ?? this.syncing,
        busy: busy ?? this.busy,
        pairPin: pairPin ?? this.pairPin,
        devices: devices ?? this.devices,
      );
}
