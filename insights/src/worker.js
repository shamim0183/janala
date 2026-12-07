// Insights worker: serves the page and passes two kinds of calls to Cloudflare's own API, so the
// browser can read the account's analytics (the API doesn't allow calls straight from a web page).
// The token comes from the viewer's browser with each call and is never stored here.
const API = 'https://api.cloudflare.com/client/v4';
const SEC = { 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer', 'Cache-Control': 'no-store' };

async function pass(req, path, init = {}) {
  const token = req.headers.get('X-CF-Token') || '';
  if (!/^[\w-]{30,80}$/.test(token)) return new Response(JSON.stringify({ errors: [{ message: 'Missing or bad token' }] }), { status: 401, headers: { 'Content-Type': 'application/json', ...SEC } });
  const r = await fetch(API + path, { ...init, headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' } });
  return new Response(r.body, { status: r.status, headers: { 'Content-Type': 'application/json', ...SEC } });
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    // only these two Cloudflare endpoints, nothing else
    if (url.pathname === '/cf/graphql' && req.method === 'POST') {
      const body = await req.text();
      if (body.length > 20000) return new Response('Too large', { status: 413 });
      return pass(req, '/graphql', { method: 'POST', body });
    }
    if (url.pathname === '/cf/accounts' && req.method === 'GET') return pass(req, '/accounts?per_page=50');
    if (url.pathname === '/cf/verify' && req.method === 'GET') return pass(req, '/user/tokens/verify');
    const res = await env.ASSETS.fetch(req);
    const h = new Headers(res.headers);
    for (const [k, v] of Object.entries(SEC)) if (k !== 'Cache-Control') h.set(k, v);
    h.set('X-Robots-Tag', 'noindex, nofollow');
    return new Response(res.body, { status: res.status, headers: h });
  },
};
