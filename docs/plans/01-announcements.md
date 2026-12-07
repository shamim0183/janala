# 1. Announcements: popup posts from the admin page

## What the owner wants
Write a post in the admin page (title, text, optional picture, optional button + link), pick who
sees it, press **Send** — it appears as a popup in every Janala app (Android phone/TV, Samsung,
LG, PC, browser, Janala Next). Each device sees a post once. Uses: news, new apps, **Eid salami**
(see below), maintenance notices.

## Data (directory worker, D1)
```sql
CREATE TABLE IF NOT EXISTS posts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL, body TEXT NOT NULL,          -- plain text, \n = new line (no HTML)
  image TEXT,                                       -- data:image/jpeg;base64 ≤ 120 KB (resized in the admin page)
  button TEXT, link TEXT,                           -- optional; link must be https:// or tel: / bkash
  audience TEXT NOT NULL DEFAULT 'all',             -- all | phone | tv | next | pc (comma list)
  starts INTEGER NOT NULL, ends INTEGER NOT NULL,   -- epoch ms
  active INTEGER NOT NULL DEFAULT 1,
  created INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS post_stats ( id INTEGER NOT NULL, day TEXT NOT NULL, seen INTEGER NOT NULL DEFAULT 0, clicked INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (id, day) );
```

## Delivery without extra Cloudflare cost
- `POST /v1/hello` already runs once per device per day. Its answer becomes
  `{ ok: true, posts: [{ id, title, body, button, link, audience, ends, img: true|false }] }`
  (active posts only, newest 3; no images inline).
- Cache the active-post list in the worker's memory for 10 minutes (one D1 read per isolate).
- Images: `GET /v1/posts/<id>.jpg` served from D1 with `Cache-Control: public, max-age=604800`
  (Cloudflare edge caches it, so D1 is read rarely). Better long-term: put images in the
  **static catalog** worker (`catalog/public/posts/<id>.jpg`) via the 6-hourly catalog job.
- Seen / clicked counts ride along with the **next** day's hello: the app keeps
  `{postId: {seen, clicked}}` in localStorage and sends it; the worker adds to `post_stats`.
- Apps also check every 6 hours while open (re-use the hello's answer cached with a timestamp; do
  **not** add a new polling endpoint).

## Apps
- **Web app** (`apps/web`): new `components/PostPopup.tsx`, styled like `WhatsNew.tsx` (brand
  stripe, `jl-modal`, `Zone trap`, `setFocus` on the button, Back closes). Show after What's new,
  never during playback (`hidden={fullscreen}` like WhatsNew) and never on `#/play` / `#/live`.
  Remember shown ids in `localStorage['janala:posts-seen']`. Filter `audience` with
  `usagePlatform()` (`android`, `android-tv`, `tizen`, `webos`, `pc`, `web`).
- **Janala Next** (`apps/flutter`): `lib/ui/post_popup.dart`, reading the hello answer in
  `lib/engine/hello.dart`; same look as `whats_new.dart`; audience `next`.
- Links: `openUrl()` (web: `lib/native.ts` `openUrl`; Flutter: `ui/app.dart` `openUrl`). On TVs
  show the link as a **QR code** instead of opening it (TVs can't open bKash / Telegram).

## Admin page (`site/static/admin.html`)
New "Posts" section: form (title, text, picture picker → canvas resize to max 900 px wide, JPEG
q=0.8, ≤ 120 KB), button text + link, audience checkboxes, start/end dates, **Preview** (renders
the popup exactly as phones will see it), **Send**. List of posts with seen / clicked per day,
**Stop** and **Delete**. Endpoints under `/v1/admin/posts` (Bearer ADMIN_TOKEN, already checked by
`admin()` in `directory/src/index.ts`).

## Eid salami (first use)
- Post: "ঈদ মোবারক! জানালা ভালো লাগলে ঈদ সালামি দিন ❤️" with the owner's **bKash / Nagad
  number + QR**, button "সালামি দিন" → `https://shop.bkash.com/...` payment link if the owner
  has one, otherwise the number is shown with a **Copy** button (no link).
- Audience all; starts the morning before Eid, ends 3 days after.
- Show the number as text + QR so TV viewers can pay from their phone.
- Never block the app; always closable; once per device.
- Eid ul-Fitr 2027 ≈ 9–10 March 2027 (check the moon-sighting date before scheduling).

## Tests
- Worker: post create / list / stop; hello returns only active posts for the right audience.
- Web: Playwright phone + TV: popup shows once, OK/Back close, remote focus lands on the button,
  hidden on the player, QR on TV instead of link.
- Flutter: widget test for the popup; CI analyze + tests.
