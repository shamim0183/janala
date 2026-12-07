/**
 * CI only: puts the official app key (the "App key" CI step: a one-way hash of a GitHub secret) into the PC app's source before
 * it is built. The web app gets it as VITE_APP_KEY. Copies built from GitHub have no key, so the
 * Janala directory (Cloudflare) can tell them apart. Never commit a real key.
 */
import { writeFileSync } from 'node:fs';
const key = process.env.JANALA_APP_KEY ?? '';
writeFileSync(new URL('../apps/hub/src/appkey.ts', import.meta.url), `// written by CI (scripts/app-key.mjs)\nexport const APP_KEY = ${JSON.stringify(key)};\n`);
console.log(key ? 'app key set' : 'no app key (a copy, or the secret is missing)');
