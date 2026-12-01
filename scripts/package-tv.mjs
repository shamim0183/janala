#!/usr/bin/env node
/**
 * Prepares Samsung (Tizen) and LG (webOS) app folders from the web build.
 *   build/tizen  → open in Tizen Studio / `tizen package -t wgt -s <cert>`
 *   build/webos  → `ares-package build/webos` then `ares-install`
 * (Both TV stores need signing certificates; see docs/INSTALL.md → "Samsung / LG TV".)
 */
import { cpSync, mkdirSync, rmSync, writeFileSync, readFileSync } from 'node:fs';

const root = new URL('../', import.meta.url).pathname;
const dist = root + 'apps/web/dist';
for (const tv of ['tizen', 'webos']) {
  const out = `${root}build/${tv}`;
  rmSync(out, { recursive: true, force: true });
  mkdirSync(out, { recursive: true });
  cpSync(dist, out, { recursive: true });
  cpSync(`${root}apps/tv/${tv}`, out, { recursive: true });
  // TV launchers need a PNG icon; reuse the SVG through an HTML-free copy if no PNG was provided
  try {
    readFileSync(`${root}apps/tv/icon.png`);
    cpSync(`${root}apps/tv/icon.png`, `${out}/icon.png`);
  } catch {
    writeFileSync(`${out}/ICON_README.txt`, 'Put a 512x512 icon.png here before packaging (export docs/brand/icon.svg).');
  }
  console.log('✓', out);
}
