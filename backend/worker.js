import { SITE_HTML } from "./site.js";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization",
};

const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const MAX_SNAPSHOT_BYTES = 1_500_000;
const MAX_PHOTO_BODY_BYTES = 4_000_000;
const MAX_PHOTOS = 16;
const MAX_PHOTO_DATA_CHARS = 450_000;

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      ...CORS_HEADERS,
    },
  });
}

function html(body, status = 200, extraHeaders = {}) {
  return new Response(body, {
    status,
    headers: {
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": "no-cache",
      ...extraHeaders,
    },
  });
}

function randomString(alphabet, length) {
  const bytes = crypto.getRandomValues(new Uint8Array(length));
  let out = "";
  for (let i = 0; i < length; i++) out += alphabet[bytes[i] % alphabet.length];
  return out;
}

function randomHex(byteLength) {
  const bytes = crypto.getRandomValues(new Uint8Array(byteLength));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

async function sha256Hex(value) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

function normalizeCode(value) {
  return String(value || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
}

function cleanText(value, maxLength, fallback = null) {
  if (typeof value !== "string") return fallback;
  const trimmed = value.trim().slice(0, maxLength);
  return trimmed.length ? trimmed : fallback;
}

function safeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

function isoDate(value) {
  const time = Date.parse(value);
  return Number.isFinite(time) ? new Date(time).toISOString() : new Date().toISOString();
}

async function readJson(request, maxBytes) {
  const text = await request.text();
  if (text.length > maxBytes) return { error: "Payload too large", status: 413 };
  try {
    const value = JSON.parse(text);
    if (!value || typeof value !== "object" || Array.isArray(value)) {
      return { error: "Expected a JSON object", status: 400 };
    }
    return { value };
  } catch {
    return { error: "Invalid JSON", status: 400 };
  }
}

async function createDevice(request, env) {
  const parsed = await readJson(request, 32_000);
  if (parsed.error) return json({ error: parsed.error }, parsed.status);
  const body = parsed.value;

  const name = cleanText(body.name, 80, "My iPhone");
  const model = cleanText(body.model, 80, null);
  const platform = cleanText(body.platform, 40, "iOS");
  const appVersion = cleanText(body.appVersion, 40, null);

  const id = randomHex(12);
  const secret = randomHex(32);
  const secretHash = await sha256Hex(secret);
  const now = new Date().toISOString();

  for (let attempt = 0; attempt < 8; attempt++) {
    const pairingCode = randomString(CODE_ALPHABET, 8);
    try {
      const insertSql =
        "INSERT INTO devices (id, secret_hash, pairing_code, name, model, platform, app_version, created_at, updated_at, last_seen_at) " +
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, NULL)";
      await env.DB.prepare(insertSql)
        .bind(id, secretHash, pairingCode, name, model, platform, appVersion, now, now)
        .run();
      return json({ deviceId: id, deviceSecret: secret, pairingCode }, 201);
    } catch (error) {
      const message = String(error && error.message ? error.message : error);
      if (!message.includes("UNIQUE")) throw error;
    }
  }
  return json({ error: "Could not create a pairing code. Try again." }, 500);
}

async function authorizedDevice(request, env, deviceId) {
  const auth = request.headers.get("Authorization") || "";
  const token = auth.startsWith("Bearer ") ? auth.slice(7).trim() : "";
  if (!token) return { response: json({ error: "Missing device credentials" }, 401) };

  const row = await env.DB.prepare(
    "SELECT id, secret_hash, perma_connect, wake_requested_at, wake_ack_at FROM devices WHERE id = ?"
  )
    .bind(deviceId)
    .first();
  if (!row) return { response: json({ error: "Unknown device" }, 404) };

  const tokenHash = await sha256Hex(token);
  if (!safeEqual(tokenHash, row.secret_hash)) {
    return { response: json({ error: "Invalid device credentials" }, 403) };
  }
  return { row };
}

async function pushSnapshot(request, env, deviceId) {
  const auth = await authorizedDevice(request, env, deviceId);
  if (auth.response) return auth.response;

  const parsed = await readJson(request, MAX_SNAPSHOT_BYTES);
  if (parsed.error) return json({ error: parsed.error }, parsed.status);

  const now = new Date().toISOString();
  const snapshotJson = JSON.stringify(parsed.value);
  const before = await env.DB.prepare(
    "SELECT perma_connect, wake_requested_at, wake_ack_at FROM devices WHERE id = ?"
  )
    .bind(deviceId)
    .first();
  const wakePending = !!before && !!before.wake_requested_at &&
    (!before.wake_ack_at || String(before.wake_ack_at) < String(before.wake_requested_at));
  await env.DB.prepare(
    "UPDATE devices SET snapshot_json = ?, updated_at = ?, last_seen_at = ?, wake_ack_at = ? WHERE id = ?"
  )
    .bind(snapshotJson, now, now, wakePending ? before.wake_requested_at : (before ? before.wake_ack_at : null), deviceId)
    .run();

  const row = await env.DB.prepare(
    "SELECT perma_connect, wake_requested_at, wake_ack_at FROM devices WHERE id = ?"
  )
    .bind(deviceId)
    .first();
  return json({ ok: true, receivedAt: now, woke: wakePending, connection: connectionState(row) });
}

async function uploadPhotos(request, env, deviceId) {
  const auth = await authorizedDevice(request, env, deviceId);
  if (auth.response) return auth.response;

  const parsed = await readJson(request, MAX_PHOTO_BODY_BYTES);
  if (parsed.error) return json({ error: parsed.error }, parsed.status);
  const body = parsed.value;
  if (!Array.isArray(body.photos)) return json({ error: "Expected a photos array" }, 400);
  if (body.photos.length > MAX_PHOTOS) return json({ error: "Too many photos" }, 400);

  const now = new Date().toISOString();
  const statements = [env.DB.prepare("DELETE FROM device_photos WHERE device_id = ?").bind(deviceId)];
  const insertSql =
    "INSERT INTO device_photos (device_id, photo_id, created_at, width, height, latitude, longitude, data_url, uploaded_at) " +
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)";
  const seen = new Set();

  for (const photo of body.photos) {
    if (!photo || typeof photo !== "object") return json({ error: "Invalid photo entry" }, 400);
    const id = cleanText(photo.id, 180, null);
    const dataUrl = typeof photo.dataUrl === "string" ? photo.dataUrl : "";
    if (!id || seen.has(id)) continue;
    if (!/^data:image\/(jpeg|jpg|png);base64,[A-Za-z0-9+/=\r\n]+$/.test(dataUrl)) {
      return json({ error: "Photo must be a base64 JPEG or PNG data URL" }, 400);
    }
    if (dataUrl.length > MAX_PHOTO_DATA_CHARS) {
      return json({ error: "A photo thumbnail is too large" }, 413);
    }

    const createdAt = isoDate(photo.createdAt);
    const width = Number.isFinite(Number(photo.width)) ? Math.round(Number(photo.width)) : null;
    const height = Number.isFinite(Number(photo.height)) ? Math.round(Number(photo.height)) : null;
    const lat = Number(photo.latitude);
    const lon = Number(photo.longitude);
    const latitude = Number.isFinite(lat) && Math.abs(lat) <= 90 ? lat : null;
    const longitude = Number.isFinite(lon) && Math.abs(lon) <= 180 ? lon : null;

    statements.push(
      env.DB.prepare(insertSql).bind(deviceId, id, createdAt, width, height, latitude, longitude, dataUrl, now)
    );
    seen.add(id);
  }

  await env.DB.batch(statements);
  return json({ ok: true, count: seen.size, uploadedAt: now });
}

function connectionState(row) {
  const requestedAt = row && row.wake_requested_at ? String(row.wake_requested_at) : null;
  const ackAt = row && row.wake_ack_at ? String(row.wake_ack_at) : null;
  const wakePending = !!requestedAt && (!ackAt || ackAt < requestedAt);
  return {
    permaConnect: !!(row && row.perma_connect),
    wakeRequestedAt: requestedAt,
    wakeAckAt: ackAt,
    wakePending,
  };
}

async function deviceByCode(env, rawCode) {
  const code = normalizeCode(decodeURIComponent(rawCode));
  if (code.length !== 8) return { error: json({ error: "Enter the 8-character pairing code." }, 400) };
  const selectSql =
    "SELECT id, pairing_code, name, model, platform, app_version, created_at, updated_at, last_seen_at, snapshot_json, perma_connect, wake_requested_at, wake_ack_at " +
    "FROM devices WHERE pairing_code = ?";
  const row = await env.DB.prepare(selectSql).bind(code).first();
  if (!row) return { error: json({ error: "No phone is paired with that code." }, 404) };
  return { row };
}

async function viewDevice(env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;
  const row = found.row;

  let snapshot = null;
  if (row.snapshot_json) {
    try {
      snapshot = JSON.parse(row.snapshot_json);
    } catch {
      snapshot = null;
    }
  }

  return json({
    device: {
      id: row.id,
      name: row.name,
      model: row.model,
      platform: row.platform,
      appVersion: row.app_version,
      createdAt: row.created_at,
      lastSeenAt: row.last_seen_at,
    },
    snapshot,
    connection: connectionState(row),
  });
}

async function setPermaConnect(request, env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;
  const parsed = await readJson(request, 4_000);
  if (parsed.error) return json({ error: parsed.error }, parsed.status);
  const enabled = parsed.value.enabled === true;

  await env.DB.prepare("UPDATE devices SET perma_connect = ? WHERE id = ?")
    .bind(enabled ? 1 : 0, found.row.id)
    .run();

  return json({
    ok: true,
    connection: connectionState({ ...found.row, perma_connect: enabled ? 1 : 0 }),
  });
}

async function requestConnect(env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;

  const now = new Date().toISOString();
  await env.DB.prepare("UPDATE devices SET wake_requested_at = ?, wake_ack_at = NULL WHERE id = ?")
    .bind(now, found.row.id)
    .run();

  return json({
    ok: true,
    requestedAt: now,
    connection: connectionState({ ...found.row, wake_requested_at: now, wake_ack_at: null }),
  });
}

async function viewPhotos(env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;
  const deviceId = found.row.id;

  const result = await env.DB.prepare(
    "SELECT photo_id, created_at, width, height, latitude, longitude, data_url " +
    "FROM device_photos WHERE device_id = ? ORDER BY created_at DESC LIMIT 16"
  )
    .bind(deviceId)
    .all();

  const photos = (result.results || []).map((row) => ({
    id: row.photo_id,
    createdAt: row.created_at,
    width: row.width,
    height: row.height,
    latitude: row.latitude,
    longitude: row.longitude,
    dataUrl: row.data_url,
  }));

  return json({ photos });
}

async function stopDevice(env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;
  const deviceId = found.row.id;

  await env.DB.batch([
    env.DB.prepare("DELETE FROM device_photos WHERE device_id = ?").bind(deviceId),
    env.DB.prepare("DELETE FROM devices WHERE id = ?").bind(deviceId),
  ]);

  return json({ ok: true, stoppedAt: new Date().toISOString() });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;

    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    try {
      if (request.method === "GET" && (path === "/" || path === "/index.html")) {
        return html(SITE_HTML);
      }

      if (request.method === "GET" && path === "/health") {
        return json({ ok: true, service: "phonewatch-api", time: new Date().toISOString() });
      }

      if (request.method === "POST" && path === "/v1/devices") {
        return await createDevice(request, env);
      }

      const snapshotMatch = path.match(/^\/v1\/devices\/([a-f0-9]{24})\/snapshot$/);
      if (snapshotMatch && request.method === "PUT") {
        return await pushSnapshot(request, env, snapshotMatch[1]);
      }

      const photoUploadMatch = path.match(/^\/v1\/devices\/([a-f0-9]{24})\/photos$/);
      if (photoUploadMatch && request.method === "PUT") {
        return await uploadPhotos(request, env, photoUploadMatch[1]);
      }

      const photosViewMatch = path.match(/^\/v1\/view\/([^/]+)\/photos$/);
      if (photosViewMatch && request.method === "GET") {
        return await viewPhotos(env, photosViewMatch[1]);
      }

      const permaMatch = path.match(/^\/v1\/view\/([^/]+)\/perma$/);
      if (permaMatch && request.method === "POST") {
        return await setPermaConnect(request, env, permaMatch[1]);
      }

      const connectMatch = path.match(/^\/v1\/view\/([^/]+)\/connect$/);
      if (connectMatch && request.method === "POST") {
        return await requestConnect(env, connectMatch[1]);
      }

      const stopMatch = path.match(/^\/v1\/view\/([^/]+)$/);
      if (stopMatch && request.method === "DELETE") {
        return await stopDevice(env, stopMatch[1]);
      }

      const viewMatch = path.match(/^\/v1\/view\/([^/]+)$/);
      if (viewMatch && request.method === "GET") {
        return await viewDevice(env, viewMatch[1]);
      }

      return json({ error: "Not found" }, 404);
    } catch (error) {
      console.error("PhoneWatch API error", error);
      return json({ error: "Something went wrong on the server." }, 500);
    }
  },
};
