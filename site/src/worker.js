// Janala site: static files come straight from Workers assets. This worker only runs for paths
// that aren't a file — big downloads stored in parts (see scripts/make-site.mjs) are joined here.
const TYPES = { apk: 'application/vnd.android.package-archive', zip: 'application/zip' };

// The link the apps put in "Share Janala". The apps read it from the workers.dev address (Cloudflare's,
// never expires) and only use it after checking it answers as Janala, so if janalabd.cv ever lapses they
// fall back to workers.dev by themselves. To switch by hand, change SHARE_URL here and merge.
const SHARE_URL = 'https://janalabd.cv';
const FALLBACK_URL = 'https://janala.janala-bd.workers.dev';

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (url.pathname === '/site.json') {
      return new Response(JSON.stringify({ app: 'janala', share: SHARE_URL, fallback: FALLBACK_URL }), {
        headers: { 'content-type': 'application/json; charset=utf-8', 'access-control-allow-origin': '*', 'cache-control': 'public, max-age=600' },
      });
    }
    if (url.pathname === '/download/next/next.json') {
      const r = await fetch('https://github.com/shamim0183/janala/releases/download/next-beta/next.json', {
        cf: { cacheTtl: 180, cacheEverything: true },
      }).catch(() => null);
      if (r && r.ok) {
        return new Response(await r.text(), {
          headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'public, max-age=180' },
        });
      }
      return new Response('{}', { status: 404, headers: { 'content-type': 'application/json' } });
    }
    // Janala Next (beta) lives on the GitHub "next-beta" release: count the download, then send the file
    const nx = url.pathname.match(/^\/download\/next\/(Janala-Next-[\w.-]+\.(apk|zip|ipa))$/);
    if (nx) {
      ctx.waitUntil(
        fetch('https://janala-directory.janala-bd.workers.dev/v1/dl', {
          method: 'POST',
          headers: { 'content-type': 'application/json', 'cf-connecting-ip': request.headers.get('cf-connecting-ip') || '' },
          body: JSON.stringify({ file: nx[1] }),
        }).catch(() => {}),
      );
      return Response.redirect(`https://github.com/shamim0183/janala/releases/download/next-beta/${nx[1]}`, 302);
    }
    const m = url.pathname.match(/^\/download\/([\w.-]+\.(apk|zip|wgt|ipk))$/);
    if (m) {
      const info = await env.ASSETS.fetch(new URL(`/download/parts/${m[1]}.json`, url));
      if (info.ok) {
        const { size, parts } = await info.json();
        const headers = {
          'content-type': TYPES[m[2]],
          'content-length': String(size),
          'content-disposition': `attachment; filename="${m[1]}"`,
          'cache-control': 'no-cache',
        };
        if (request.method === 'HEAD') return new Response(null, { headers });
        if (!request.headers.get('range')) {
          ctx.waitUntil(
            fetch('https://janala-directory.janala-bd.workers.dev/v1/dl', {
              method: 'POST',
              headers: { 'content-type': 'application/json', 'cf-connecting-ip': request.headers.get('cf-connecting-ip') || '' },
              body: JSON.stringify({ file: m[1] }),
            }).catch(() => {}),
          );
        }
        const { readable, writable } = new FixedLengthStream(size);
        (async () => {
          for (let i = 0; i < parts; i++) {
            const r = await env.ASSETS.fetch(new URL(`/download/parts/${m[1]}.${i}`, url));
            await r.body.pipeTo(writable, { preventClose: i < parts - 1 });
          }
        })().catch((e) => writable.abort(e));
        return new Response(readable, { headers });
      }
    }
    // Existing Samsung Tizen / LG webOS TVs save tv.json from an earlier launch; when a newer
    // Normal release deploys, the old hashed entry/css filename is removed from ASSETS. Serving
    // the current tv.json target with no-store lets every existing TV boot cleanly without 404ing
    // or falsely marking the update bad and falling back to an ancient local copy (Sig 46e04058a04022a8).
    const tvAsset = url.pathname.match(/^\/tv\/(tizen|webos)\/assets\/(index-legacy|polyfills-legacy|index)-[^/]+\.(js|css)$/);
    if (tvAsset) {
      const plat = tvAsset[1];
      const kind = tvAsset[2];
      const manifestRes = await env.ASSETS.fetch(new URL(`/tv/${plat}/tv.json`, url));
      if (manifestRes.ok) {
        const manifest = await manifestRes.json().catch(() => null);
        const target = manifest && (kind === 'index-legacy' ? manifest.entry : kind === 'polyfills-legacy' ? manifest.poly : manifest.css);
        if (target) {
          const clean = String(target).replace(/^\.\//, '');
          const assetRes = await env.ASSETS.fetch(new URL(`/tv/${plat}/${clean}`, url));
          if (assetRes.ok) {
            const headers = new Headers(assetRes.headers);
            headers.set('access-control-allow-origin', '*');
            headers.set('cache-control', 'no-store');
            return new Response(assetRes.body, { status: 200, headers });
          }
        }
      }
    }
    return env.ASSETS.fetch(request);
  },
};
