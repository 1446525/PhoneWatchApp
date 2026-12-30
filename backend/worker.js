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
const MAX_SCREEN_BODY_BYTES = 2_600_000;
const MAX_SCREEN_DATA_CHARS = 700_000;
const MAX_APP_SCREENS = 6;
const MAX_APP_SCREEN_DATA_CHARS = 180_000;
const MAX_APP_SCREEN_TOTAL_CHARS = 950_000;
const SCREEN_LIVE_TTL_MS = 60_000;
const IMAGE_DATA_URL_RE = /^data:image\/(jpeg|jpg|png|webp);base64,[A-Za-z0-9+/=\r\n]+$/;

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

const MAX_BLOCKED_DOMAINS = 50;

function normalizeDomain(value) {
  if (typeof value !== "string") return null;
  let raw = value.trim().toLowerCase();
  if (!raw) return null;
  try {
    if (!/^[a-z][a-z0-9+.-]*:\/\//.test(raw)) raw = "http://" + raw;
    raw = new URL(raw).hostname.toLowerCase();
  } catch {
    return null;
  }
  raw = raw.replace(/^www\./, "").replace(/\.$/, "");
  if (!raw || raw.length > 253) return null;
  const labels = raw.split(".");
  if (labels.length < 2) return null;
  if (!labels.every((label) => /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(label))) return null;
  const tld = labels[labels.length - 1];
  if (!(/^[a-z]{2,}$/.test(tld) || /^xn--[a-z0-9-]+$/.test(tld))) return null;
  return raw;
}

function parseBlockedDomains(text) {
  if (typeof text !== "string" || !text) return [];
  try {
    const stored = JSON.parse(text);
    if (!Array.isArray(stored)) return [];
    const domains = [];
    for (const entry of stored) {
      const domain = normalizeDomain(entry);
      if (domain && !domains.includes(domain)) domains.push(domain);
      if (domains.length >= MAX_BLOCKED_DOMAINS) break;
    }
    return domains;
  } catch {
    return [];
  }
}

function screenState(row, nowMs = Date.now()) {
  const liveUntilMs = row && row.screen_live_until ? Date.parse(String(row.screen_live_until)) : NaN;
  const live = !!(row && row.screen_live) && Number.isFinite(liveUntilMs) && liveUntilMs > nowMs;
  const requestedAt = row && row.screen_requested_at ? String(row.screen_requested_at) : null;
  const ackAt = row && row.screen_ack_at ? String(row.screen_ack_at) : null;
  const pending = !!requestedAt && (!ackAt || ackAt < requestedAt);
  return { live, requestedAt, ackAt, pending };
}

function cleanAppScreens(raw) {
  if (!Array.isArray(raw)) return [];
  const screens = [];
  let totalChars = 0;
  for (const entry of raw) {
    if (!entry || typeof entry !== "object") continue;
    const dataUrl = typeof entry.dataUrl === "string" ? entry.dataUrl : "";
    if (!IMAGE_DATA_URL_RE.test(dataUrl) || dataUrl.length > MAX_APP_SCREEN_DATA_CHARS) continue;
    if (totalChars + dataUrl.length > MAX_APP_SCREEN_TOTAL_CHARS) break;
    const appName = cleanText(entry.appName, 60, "App");
    const bundleID = cleanText(entry.bundleID, 120, null);
    const id = cleanText(entry.id, 160, bundleID || appName);
    screens.push({
      id,
      appName,
      bundleID,
      capturedAt: isoDate(entry.capturedAt),
      width: Number.isFinite(Number(entry.width)) ? Math.round(Number(entry.width)) : null,
      height: Number.isFinite(Number(entry.height)) ? Math.round(Number(entry.height)) : null,
      dataUrl,
    });
    totalChars += dataUrl.length;
    if (screens.length >= MAX_APP_SCREENS) break;
  }
  return screens;
}

function parseAppScreens(text) {
  if (typeof text !== "string" || !text) return [];
  try {
    return cleanAppScreens(JSON.parse(text));
  } catch {
    return [];
  }
}

function screenFromRow(row) {
  if (!row || !row.data_url) return null;
  return {
    capturedAt: row.captured_at,
    width: row.width,
    height: row.height,
    dataUrl: row.data_url,
    appScreens: parseAppScreens(row.app_screens_json),
  };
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
    "SELECT id, secret_hash, perma_connect, wake_requested_at, wake_ack_at, blocked_domains_json, screen_live, screen_live_until, screen_requested_at, screen_ack_at FROM devices WHERE id = ?"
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
    "SELECT perma_connect, wake_requested_at, wake_ack_at, blocked_domains_json, screen_live, screen_live_until, screen_requested_at, screen_ack_at FROM devices WHERE id = ?"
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
    "SELECT perma_connect, wake_requested_at, wake_ack_at, blocked_domains_json, screen_live, screen_live_until, screen_requested_at, screen_ack_at FROM devices WHERE id = ?"
  )
    .bind(deviceId)
    .first();
  const commands = await deliverPendingCommands(env, deviceId, now);
  return json({
    ok: true,
    receivedAt: now,
    woke: wakePending,
    connection: connectionState(row),
    blockedDomains: parseBlockedDomains(row && row.blocked_domains_json),
    screenState: screenState(row),
    commands,
  });
}

async function deliverPendingCommands(env, deviceId, now) {
  const pending = await env.DB.prepare(
    "SELECT id, kind, action, created_at FROM device_commands WHERE device_id = ? AND status = 'pending' ORDER BY created_at ASC LIMIT 5"
  )
    .bind(deviceId)
    .all();
  const rows = pending.results || [];
  if (!rows.length) return [];
  const statements = rows.map((row) =>
    env.DB.prepare("UPDATE device_commands SET status = 'delivered', delivered_at = ? WHERE id = ? AND status = 'pending'")
      .bind(now, row.id)
  );
  await env.DB.batch(statements);
  return rows.map((row) => ({ id: row.id, kind: row.kind, action: row.action, createdAt: row.created_at }));
}

function commandFromRow(row) {
  return {
    id: row.id,
    kind: row.kind,
    action: row.action,
    status: row.status,
    createdAt: row.created_at,
    deliveredAt: row.delivered_at,
    completedAt: row.completed_at,
    result: row.result,
  };
}

async function recentCommands(env, deviceId) {
  const result = await env.DB.prepare(
    "SELECT id, kind, action, status, created_at, delivered_at, completed_at, result FROM device_commands WHERE device_id = ? ORDER BY created_at DESC LIMIT 8"
  )
    .bind(deviceId)
    .all();
  return (result.results || []).map(commandFromRow);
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
    "SELECT id, pairing_code, name, model, platform, app_version, created_at, updated_at, last_seen_at, snapshot_json, perma_connect, wake_requested_at, wake_ack_at, blocked_domains_json, screen_live, screen_live_until, screen_requested_at, screen_ack_at " +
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
    blockedDomains: parseBlockedDomains(row.blocked_domains_json),
    screenState: screenState(row),
    commands: await recentCommands(env, row.id),
  });
}

async function queueCommand(request, env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;
  const parsed = await readJson(request, 4_000);
  if (parsed.error) return json({ error: parsed.error }, parsed.status);
  const kind = cleanText(parsed.value.kind, 20, "").toLowerCase();
  const action = cleanText(parsed.value.action, 10, "").toLowerCase();
  if (!["wifi", "bluetooth"].includes(kind)) return json({ error: "Unknown control" }, 400);
  if (!["on", "off"].includes(action)) return json({ error: "Expected on or off" }, 400);

  const deviceId = found.row.id;
  const id = randomHex(8);
  const now = new Date().toISOString();
  await env.DB.batch([
    env.DB.prepare(
      "UPDATE device_commands SET status = 'superseded', completed_at = ? WHERE device_id = ? AND kind = ? AND status IN ('pending', 'delivered')"
    ).bind(now, deviceId, kind),
    env.DB.prepare(
      "INSERT INTO device_commands (id, device_id, kind, action, status, created_at) VALUES (?, ?, ?, ?, 'pending', ?)"
    ).bind(id, deviceId, kind, action, now),
  ]);

  return json({
    ok: true,
    command: commandFromRow({
      id,
      kind,
      action,
      status: "pending",
      created_at: now,
      delivered_at: null,
      completed_at: null,
      result: null,
    }),
  }, 201);
}

async function acknowledgeCommand(request, env, deviceId) {
  const auth = await authorizedDevice(request, env, deviceId);
  if (auth.response) return auth.response;
  const parsed = await readJson(request, 8_000);
  if (parsed.error) return json({ error: parsed.error }, parsed.status);
  const id = cleanText(parsed.value.id, 64, null);
  const status = cleanText(parsed.value.status, 20, "done").toLowerCase();
  const resultText = cleanText(parsed.value.result, 240, null);
  if (!id) return json({ error: "Missing command id" }, 400);
  if (!["done", "failed", "fallback"].includes(status)) return json({ error: "Invalid command status" }, 400);

  const now = new Date().toISOString();
  await env.DB.prepare(
    "UPDATE device_commands SET status = ?, completed_at = ?, result = ? WHERE id = ? AND device_id = ?"
  )
    .bind(status, now, resultText, id, deviceId)
    .run();
  return json({ ok: true });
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

async function getDeviceBlocks(request, env, deviceId) {
  const auth = await authorizedDevice(request, env, deviceId);
  if (auth.response) return auth.response;
  return json({ blockedDomains: parseBlockedDomains(auth.row.blocked_domains_json) });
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

async function updateViewerBlocks(request, env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;
  let domains = parseBlockedDomains(found.row.blocked_domains_json);

  if (request.method === "POST") {
    const parsed = await readJson(request, 4_000);
    if (parsed.error) return json({ error: parsed.error }, parsed.status);
    const domain = normalizeDomain(parsed.value.domain);
    if (!domain) return json({ error: "Enter a domain like example.com." }, 400);
    if (!domains.includes(domain)) {
      if (domains.length >= MAX_BLOCKED_DOMAINS) return json({ error: "Too many blocked domains." }, 400);
      domains.push(domain);
    }
  } else if (request.method === "DELETE") {
    const url = new URL(request.url);
    const domain = normalizeDomain(url.searchParams.get("domain") || "");
    if (!domain) return json({ error: "Missing domain." }, 400);
    domains = domains.filter((entry) => entry !== domain);
  } else {
    return json({ error: "Method not allowed" }, 405);
  }

  const now = new Date().toISOString();
  await env.DB.prepare("UPDATE devices SET blocked_domains_json = ?, updated_at = ? WHERE id = ?")
    .bind(JSON.stringify(domains), now, found.row.id)
    .run();
  return json({ ok: true, blockedDomains: domains });
}

async function getDeviceScreenState(request, env, deviceId) {
  const auth = await authorizedDevice(request, env, deviceId);
  if (auth.response) return auth.response;
  return json({ ok: true, screenState: screenState(auth.row) });
}

async function uploadScreen(request, env, deviceId) {
  const auth = await authorizedDevice(request, env, deviceId);
  if (auth.response) return auth.response;

  const parsed = await readJson(request, MAX_SCREEN_BODY_BYTES);
  if (parsed.error) return json({ error: parsed.error }, parsed.status);
  const body = parsed.value;

  const dataUrl = typeof body.dataUrl === "string" ? body.dataUrl : "";
  if (!dataUrl) return json({ error: "Missing screen image" }, 400);
  if (dataUrl.length > MAX_SCREEN_DATA_CHARS) return json({ error: "Screen image is too large" }, 413);
  if (!IMAGE_DATA_URL_RE.test(dataUrl)) {
    return json({ error: "Screen must be a base64 JPEG or PNG data URL" }, 400);
  }

  const now = new Date().toISOString();
  const capturedAt = isoDate(body.capturedAt);
  const width = Number.isFinite(Number(body.width)) ? Math.round(Number(body.width)) : null;
  const height = Number.isFinite(Number(body.height)) ? Math.round(Number(body.height)) : null;

  let appScreensJson = null;
  if (Array.isArray(body.appScreens)) {
    const screens = cleanAppScreens(body.appScreens);
    appScreensJson = screens.length ? JSON.stringify(screens) : "[]";
  } else {
    const existing = await env.DB.prepare(
      "SELECT app_screens_json FROM device_screens WHERE device_id = ?"
    )
      .bind(deviceId)
      .first();
    appScreensJson = existing && existing.app_screens_json ? existing.app_screens_json : null;
  }

  await env.DB.batch([
    env.DB.prepare(
      "INSERT INTO device_screens (device_id, captured_at, width, height, data_url, app_screens_json, uploaded_at) " +
      "VALUES (?, ?, ?, ?, ?, ?, ?) " +
      "ON CONFLICT(device_id) DO UPDATE SET captured_at = excluded.captured_at, width = excluded.width, " +
      "height = excluded.height, data_url = excluded.data_url, app_screens_json = excluded.app_screens_json, uploaded_at = excluded.uploaded_at"
    ).bind(deviceId, capturedAt, width, height, dataUrl, appScreensJson, now),
    env.DB.prepare("UPDATE devices SET screen_ack_at = ? WHERE id = ?").bind(now, deviceId),
  ]);

  return json({ ok: true, screenState: screenState({ ...auth.row, screen_ack_at: now }) });
}

async function viewScreen(env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;

  const row = await env.DB.prepare(
    "SELECT captured_at, width, height, data_url, app_screens_json FROM device_screens WHERE device_id = ?"
  )
    .bind(found.row.id)
    .first();

  return json({ screen: screenFromRow(row), screenState: screenState(found.row) });
}

async function setScreenState(request, env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;
  const parsed = await readJson(request, 4_000);
  if (parsed.error) return json({ error: parsed.error }, parsed.status);
  const body = parsed.value;

  const now = new Date().toISOString();
  const liveUntil = new Date(Date.now() + SCREEN_LIVE_TTL_MS).toISOString();
  let live = found.row.screen_live ? 1 : 0;
  let liveUntilValue = found.row.screen_live_until || null;
  let requestedAt = found.row.screen_requested_at || null;
  let ackAt = found.row.screen_ack_at || null;

  if (body.live === true) {
    live = 1;
    liveUntilValue = liveUntil;
    if (body.keepalive !== true) {
      requestedAt = now;
      ackAt = null;
    }
  } else if (body.live === false) {
    live = 0;
    liveUntilValue = null;
  }
  if (body.capture === true) {
    requestedAt = now;
    ackAt = null;
  }

  await env.DB.prepare(
    "UPDATE devices SET screen_live = ?, screen_live_until = ?, screen_requested_at = ?, screen_ack_at = ? WHERE id = ?"
  )
    .bind(live, liveUntilValue, requestedAt, ackAt, found.row.id)
    .run();

  return json({
    ok: true,
    screenState: screenState({
      screen_live: live,
      screen_live_until: liveUntilValue,
      screen_requested_at: requestedAt,
      screen_ack_at: ackAt,
    }),
  });
}

async function stopDevice(env, rawCode) {
  const found = await deviceByCode(env, rawCode);
  if (found.error) return found.error;
  const deviceId = found.row.id;

  await env.DB.batch([
    env.DB.prepare("DELETE FROM device_photos WHERE device_id = ?").bind(deviceId),
    env.DB.prepare("DELETE FROM device_screens WHERE device_id = ?").bind(deviceId),
    env.DB.prepare("DELETE FROM device_commands WHERE device_id = ?").bind(deviceId),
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

      const deviceScreenMatch = path.match(/^\/v1\/devices\/([a-f0-9]{24})\/screen$/);
      if (deviceScreenMatch && request.method === "GET") {
        return await getDeviceScreenState(request, env, deviceScreenMatch[1]);
      }
      if (deviceScreenMatch && request.method === "PUT") {
        return await uploadScreen(request, env, deviceScreenMatch[1]);
      }

      const screenViewMatch = path.match(/^\/v1\/view\/([^/]+)\/screen$/);
      if (screenViewMatch && request.method === "GET") {
        return await viewScreen(env, screenViewMatch[1]);
      }
      if (screenViewMatch && request.method === "POST") {
        return await setScreenState(request, env, screenViewMatch[1]);
      }

      const commandAckMatch = path.match(/^\/v1\/devices\/([a-f0-9]{24})\/commands\/ack$/);
      if (commandAckMatch && request.method === "POST") {
        return await acknowledgeCommand(request, env, commandAckMatch[1]);
      }

      const blocksDeviceMatch = path.match(/^\/v1\/devices\/([a-f0-9]{24})\/blocks$/);
      if (blocksDeviceMatch && request.method === "GET") {
        return await getDeviceBlocks(request, env, blocksDeviceMatch[1]);
      }

      const blocksViewMatch = path.match(/^\/v1\/view\/([^/]+)\/blocks$/);
      if (blocksViewMatch && (request.method === "POST" || request.method === "DELETE")) {
        return await updateViewerBlocks(request, env, blocksViewMatch[1]);
      }

      const commandMatch = path.match(/^\/v1\/view\/([^/]+)\/command$/);
      if (commandMatch && request.method === "POST") {
        return await queueCommand(request, env, commandMatch[1]);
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
