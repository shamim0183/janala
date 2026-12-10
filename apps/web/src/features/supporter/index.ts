/**
 * Clean Architecture feature facade for Voluntary bKash Supporter & Theme Previews (Normal Janala).
 * Mirrors `apps/flutter/lib/features/supporter/` 1:1.
 */
export {
  fetchSupportInfo,
  JANALA_THEMES,
  markSupportPopupShown,
  setAppTheme,
  shouldShowSupportPopup,
  startThemePreview,
  stopThemePreview,
  submitSupportRequest,
  supporterDaysLeft,
  supportBankQrUrl,
  supportQrUrl,
  useSyncState as useSupporterState,
} from '../../lib/sync';
