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
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  last_seen_at TEXT,
  perma_connect INTEGER NOT NULL DEFAULT 0,
  wake_requested_at TEXT,
  wake_ack_at TEXT
);

-- Existing databases also need:
--   ALTER TABLE devices ADD COLUMN perma_connect INTEGER NOT NULL DEFAULT 0;
--   ALTER TABLE devices ADD COLUMN wake_requested_at TEXT;
--   ALTER TABLE devices ADD COLUMN wake_ack_at TEXT;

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
