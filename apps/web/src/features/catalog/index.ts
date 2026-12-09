/**
 * Clean Architecture feature facade for BDIX Server Catalog & Manual Server Verification (Normal Janala).
 * Mirrors `apps/flutter/lib/features/catalog/` 1:1.
 */
export {
  addServer,
  discover,
  freshChannelUrl,
  init,
  refresh,
  removeServer,
  rescan,
  resolveTitle,
} from '../../lib/engine';
export { useStore as useCatalogStore } from '../../lib/store';
