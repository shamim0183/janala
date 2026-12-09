/**
 * Clean Architecture feature facade for Cross-Device QR & 4-Digit PIN Sync (Normal Janala).
 * Mirrors `apps/flutter/lib/features/sync/` 1:1.
 */
export {
  createPairPin,
  ensureSyncRoom,
  getSyncKey,
  pairWithInputResult,
  pullSync,
  pushSyncNow,
  qrPayloadFor,
  unlinkSync,
  useSyncState,
} from '../../lib/sync';
