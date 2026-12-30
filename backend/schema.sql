CREATE TABLE IF NOT EXISTS devices (
  id TEXT PRIMARY KEY,
  secret_hash TEXT NOT NULL,
  pairing_code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  model TEXT,
  platform TEXT,
  app_version TEXT,
  snapshot_json TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  last_seen_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_devices_pairing_code ON devices (pairing_code);
