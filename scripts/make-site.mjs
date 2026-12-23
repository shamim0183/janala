/**
 * Builds site/public for Cloudflare:
 *   /                         download page (site/static)
 *   /app/…                    the web app = auto-update bundle for the PC app
 *   /app/version.json         version + SHA-256 of every file
 *   /app/bundle.zip           same bundle for Android live updates
 *   /download/…               Janala-Android.apk, Janala-Windows.zip (when present)
 * usage: APP_VERSION=0.1.42 node scripts/make-site.mjs [--apk path] [--winzip path]
 */
import { createHash } from 'node:crypto';
import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, join, relative } from 'node:path';
import { guidePages, UPDATED } from './site-guides.mjs';

const root = new URL('..', import.meta.url).pathname;
const out = join(root, 'site/public');
const web = join(root, 'apps/web/dist');
const arg = (n) => {
  const i = process.argv.indexOf(n);
  return i > 0 ? process.argv[i + 1] : undefined;
};
const version = process.env.APP_VERSION;
if (!/^\d+\.\d+\.\d+$/.test(version ?? '')) throw new Error('set APP_VERSION=x.y.z');
if (!existsSync(join(web, 'index.html'))) throw new Error('build apps/web first');

// levels: bump when the native side gains something the UI needs
const MIN_HUB = 2;
const MIN_NATIVE = 2;
const HUB_LEVEL = 5;
const ANDROID_LEVEL = 38;

rmSync(out, { recursive: true, force: true });
cpSync(join(root, 'site/static'), out, { recursive: true });
writeFileSync(join(out, 'en.html'), englishPage(readFileSync(join(out, 'index.html'), 'utf8')));
let guideUrls = '';
for (const g of guidePages()) {
  const file = join(out, `${g.path}.html`);
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, g.html);
  guideUrls += `  <url>\n    <loc>https://janalabd.cv${g.path}</loc>\n    <lastmod>${UPDATED}</lastmod>\n  </url>\n`;
}
const sitemap = join(out, 'sitemap.xml');
writeFileSync(sitemap, readFileSync(sitemap, 'utf8').replace('</urlset>', `${guideUrls}</urlset>`));
cpSync(web, join(out, 'app'), { recursive: true });
// Samsung / LG self-update: the TV apps run the newest copy from here (see apps/tv/loader.js)
for (const tv of ['tizen', 'webos']) {
  const dir = join(root, 'build', tv);
  if (existsSync(join(dir, 'tv.json'))) cpSync(dir, join(out, 'tv', tv), { recursive: true });
}

const walk = (d) => readdirSync(d).flatMap((n) => (statSync(join(d, n)).isDirectory() ? walk(join(d, n)) : [join(d, n)]));
const files = walk(join(out, 'app'))
  .map((f) => ({ p: relative(join(out, 'app'), f).split('\\').join('/'), h: createHash('sha256').update(readFileSync(f)).digest('hex') }))
  .filter((f) => !f.p.startsWith('.'));

execFileSync('zip', ['-q', '-r', '-9', join(out, 'app/bundle.zip'), '.', '-x', '.*'], { cwd: web });

mkdirSync(join(out, 'download'), { recursive: true });
const apk = arg('--apk');
const win = arg('--winzip');
const mac = arg('--maczip');
const linux = arg('--linuxzip');
// Workers assets are capped at 25 MiB each, so big downloads are stored in 20 MiB parts
// (download/parts/<name>.<i>) and site/src/worker.js streams them back as one file.
const PART = 20 * 1024 * 1024;
function addDownload(src, name) {
  const buf = readFileSync(src);
  if (buf.length <= PART) return cpSync(src, join(out, 'download', name));
  mkdirSync(join(out, 'download/parts'), { recursive: true });
  const parts = Math.ceil(buf.length / PART);
  for (let i = 0; i < parts; i++) writeFileSync(join(out, `download/parts/${name}.${i}`), buf.subarray(i * PART, (i + 1) * PART));
  writeFileSync(join(out, `download/parts/${name}.json`), JSON.stringify({ size: buf.length, parts }));
}
if (apk && existsSync(apk)) addDownload(apk, 'Janala-Android.apk');
if (win && existsSync(win)) addDownload(win, 'Janala-Windows.zip');
if (mac && existsSync(mac)) addDownload(mac, 'Janala-Mac.zip');
if (linux && existsSync(linux)) addDownload(linux, 'Janala-Linux.zip');
const wgt = arg('--wgt');
const ipk = arg('--ipk');
if (wgt && existsSync(wgt)) addDownload(wgt, 'Janala-Samsung.wgt');
if (ipk && existsSync(ipk)) addDownload(ipk, 'Janala-LG.ipk');

const SITE = 'https://janala.janala-bd.workers.dev';
writeFileSync(
  join(out, 'app/version.json'),
  JSON.stringify(
    {
      version,
      minHub: MIN_HUB,
      minNative: MIN_NATIVE,
      hub: { level: HUB_LEVEL, url: `${SITE}/#windows` },
      android: { level: ANDROID_LEVEL, url: `${SITE}/download/Janala-Android.apk` },
      files,
    },
    null,
    0,
  ),
);
console.log(`site ready: ${files.length} files, version ${version}`);

/**
 * janalabd.cv/en: the same page with its own address, title and description, so search engines can list
 * the English version. The body text is switched by the page's own script (it sees the /en path).
 */
function englishPage(html) {
  const [, title, desc] = html.match(/en:\['([^']+)','([^']+)'\]\}\[curLang\]/) ?? [];
  if (!title) throw new Error('English title/description not found in site/static/index.html');
  const swap = (from, to) => {
    if (!from.test(html)) throw new Error(`en.html: ${from} not found`);
    html = html.replace(from, (_, a, b) => a + to + b);
  };
  const t = title.replace(/&/g, '&amp;');
  swap(/(<html lang=")bn(")/, 'en');
  swap(/(<title>)[^<]*(<\/title>)/, t);
  swap(/(<link rel="canonical" href=")[^"]*(")/, 'https://janalabd.cv/en');
  swap(/(<meta property="og:url" content=")[^"]*(")/, 'https://janalabd.cv/en');
  swap(/(<meta property="og:locale" content=")[^"]*(")/, 'en_US');
  swap(/(<meta property="og:locale:alternate" content=")[^"]*(")/, 'bn_BD');
  for (const k of ['property="og:title"', 'name="twitter:title"']) swap(new RegExp(`(<meta ${k} content=")[^"]*(")`), t);
  for (const k of ['name="description"', 'property="og:description"', 'name="twitter:description"']) swap(new RegExp(`(<meta ${k} content=")[^"]*(")`), desc);
  for (const k of ['property="og:image"', 'property="og:image:secure_url"', 'name="twitter:image"']) swap(new RegExp(`(<meta ${k} content=")[^"]*(")`), 'https://janalabd.cv/img/share-en.jpg');
  // the FAQ data is in Bangla; this page shows the questions in English
  return html.replace(/(<script type="application\/ld\+json">)([\s\S]*?)(<\/script>)/, (_, a, json, b) => {
    const data = JSON.parse(json);
    data['@graph'] = data['@graph'].filter((x) => x['@type'] !== 'FAQPage');
    return `${a}\n${JSON.stringify(data)}\n${b}`;
  });
}
