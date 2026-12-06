-- Janala community directory (Cloudflare D1 / SQLite)
CREATE TABLE IF NOT EXISTS servers (
  id          TEXT PRIMARY KEY,           -- same id the app computes (serverIdFor)
  url         TEXT NOT NULL UNIQUE,       -- secrets already stripped
  kind        TEXT NOT NULL,
  name        TEXT NOT NULL,
  roots       TEXT,                       -- JSON array of sub-paths
  status      TEXT NOT NULL DEFAULT 'pending',  -- pending | verified | blocked
  created_at  INTEGER NOT NULL,
  verified_at INTEGER,
  submitter   TEXT,                       -- salted hash of IP (never the IP itself)
  reports     INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS servers_status ON servers(status);

-- which ISP (autonomous system) can reach which server — filled by the apps
CREATE TABLE IF NOT EXISTS reach (
  server_id TEXT NOT NULL,
  asn       INTEGER NOT NULL,
  isp       TEXT,
  ok        INTEGER NOT NULL DEFAULT 0,
  fail      INTEGER NOT NULL DEFAULT 0,
  last_ok   INTEGER,
  PRIMARY KEY (server_id, asn)
);

-- distinct people who confirmed a server works (2 needed for "verified")
CREATE TABLE IF NOT EXISTS witness (
  server_id TEXT NOT NULL,
  ip_hash   TEXT NOT NULL,
  PRIMARY KEY (server_id, ip_hash)
);

CREATE TABLE IF NOT EXISTS rate (
  key   TEXT PRIMARY KEY,
  count INTEGER NOT NULL,
  reset INTEGER NOT NULL
);

-- TV ⇄ phone pairing codes (10 minute lifetime)
CREATE TABLE IF NOT EXISTS pairs (
  code    TEXT PRIMARY KEY,
  url     TEXT,
  created INTEGER NOT NULL
);

-- Cached JSON responses (avoids repeated full-table D1 reads)
CREATE TABLE IF NOT EXISTS resp_cache (
  key     TEXT PRIMARY KEY,
  body    TEXT NOT NULL,
  expires INTEGER NOT NULL
);

-- usage per day and device type (from each device's once-a-day report); h0..h23 = minutes in that hour (Bangladesh time)
CREATE TABLE IF NOT EXISTS usage (day TEXT NOT NULL, plat TEXT NOT NULL, devices INTEGER NOT NULL DEFAULT 0, opens INTEGER NOT NULL DEFAULT 0, minutes INTEGER NOT NULL DEFAULT 0, h0 INTEGER NOT NULL DEFAULT 0, h1 INTEGER NOT NULL DEFAULT 0, h2 INTEGER NOT NULL DEFAULT 0, h3 INTEGER NOT NULL DEFAULT 0, h4 INTEGER NOT NULL DEFAULT 0, h5 INTEGER NOT NULL DEFAULT 0, h6 INTEGER NOT NULL DEFAULT 0, h7 INTEGER NOT NULL DEFAULT 0, h8 INTEGER NOT NULL DEFAULT 0, h9 INTEGER NOT NULL DEFAULT 0, h10 INTEGER NOT NULL DEFAULT 0, h11 INTEGER NOT NULL DEFAULT 0, h12 INTEGER NOT NULL DEFAULT 0, h13 INTEGER NOT NULL DEFAULT 0, h14 INTEGER NOT NULL DEFAULT 0, h15 INTEGER NOT NULL DEFAULT 0, h16 INTEGER NOT NULL DEFAULT 0, h17 INTEGER NOT NULL DEFAULT 0, h18 INTEGER NOT NULL DEFAULT 0, h19 INTEGER NOT NULL DEFAULT 0, h20 INTEGER NOT NULL DEFAULT 0, h21 INTEGER NOT NULL DEFAULT 0, h22 INTEGER NOT NULL DEFAULT 0, h23 INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (day, plat));
-- website downloads per day and file
CREATE TABLE IF NOT EXISTS downloads (day TEXT NOT NULL, file TEXT NOT NULL, n INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (day, file));
