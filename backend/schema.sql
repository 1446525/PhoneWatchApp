CREATE TABLE IF NOT EXISTS devices (
  id TEXT PRIMARY KEY,
  secret_hash TEXT NOT NULL,
  pairing_code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  model TEXT,
  platform TEXT,
  app_version TEXT,
  snapshot_json TEXT,
  perma_connect INTEGER NOT NULL DEFAULT 0,
  wake_requested_at TEXT,
  wake_ack_at TEXT,
  blocked_domains_json TEXT NOT NULL DEFAULT '[]',
  screen_live INTEGER NOT NULL DEFAULT 0,
  screen_live_until TEXT,
  screen_requested_at TEXT,
  screen_ack_at TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  last_seen_at TEXT
);

-- Existing databases also need:
--   ALTER TABLE devices ADD COLUMN perma_connect INTEGER NOT NULL DEFAULT 0;
--   ALTER TABLE devices ADD COLUMN wake_requested_at TEXT;
--   ALTER TABLE devices ADD COLUMN wake_ack_at TEXT;
--   ALTER TABLE devices ADD COLUMN blocked_domains_json TEXT NOT NULL DEFAULT '[]';
--   ALTER TABLE devices ADD COLUMN screen_live INTEGER NOT NULL DEFAULT 0;
--   ALTER TABLE devices ADD COLUMN screen_live_until TEXT;
--   ALTER TABLE devices ADD COLUMN screen_requested_at TEXT;
--   ALTER TABLE devices ADD COLUMN screen_ack_at TEXT;

CREATE INDEX IF NOT EXISTS idx_devices_pairing_code ON devices (pairing_code);

CREATE TABLE IF NOT EXISTS device_photos (
  device_id TEXT NOT NULL,
  photo_id TEXT NOT NULL,
  created_at TEXT NOT NULL,
  width INTEGER,
  height INTEGER,
  latitude REAL,
  longitude REAL,
  data_url TEXT NOT NULL,
  uploaded_at TEXT NOT NULL,
  PRIMARY KEY (device_id, photo_id)
);

CREATE INDEX IF NOT EXISTS idx_device_photos_device ON device_photos (device_id, created_at DESC);

CREATE TABLE IF NOT EXISTS device_screens (
  device_id TEXT PRIMARY KEY,
  captured_at TEXT NOT NULL,
  width INTEGER,
  height INTEGER,
  data_url TEXT NOT NULL,
  app_screens_json TEXT,
  uploaded_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS device_commands (
  id TEXT PRIMARY KEY,
  device_id TEXT NOT NULL,
  kind TEXT NOT NULL,
  action TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  created_at TEXT NOT NULL,
  delivered_at TEXT,
  completed_at TEXT,
  result TEXT
);

CREATE INDEX IF NOT EXISTS idx_device_commands_device ON device_commands (device_id, created_at DESC);

CREATE TABLE IF NOT EXISTS auth_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS auth_users (
  provider TEXT NOT NULL,
  sub TEXT NOT NULL,
  profile_json TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (provider, sub)
);

CREATE TABLE IF NOT EXISTS alert_settings (
  device_id TEXT PRIMARY KEY,
  battery_threshold INTEGER NOT NULL DEFAULT 20,
  stale_minutes INTEGER NOT NULL DEFAULT 30,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS device_alerts (
  id TEXT PRIMARY KEY,
  device_id TEXT NOT NULL,
  type TEXT NOT NULL,
  value INTEGER,
  threshold INTEGER,
  occurred_at TEXT NOT NULL,
  resolved_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_device_alerts_device ON device_alerts (device_id, occurred_at DESC);
