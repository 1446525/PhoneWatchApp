import { SITE_HTML } from "./site.js";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization",
};

const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const MAX_SNAPSHOT_BYTES = 400_000;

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

async function pushSnapshot(request, env, deviceId) {
  const auth = request.headers.get("Authorization") || "";
  const token = auth.startsWith("Bearer ") ? auth.slice(7).trim() : "";
  if (!token) return json({ error: "Missing device credentials" }, 401);

  const row = await env.DB.prepare("SELECT id, secret_hash FROM devices WHERE id = ?")
    .bind(deviceId)
    .first();
  if (!row) return json({ error: "Unknown device" }, 404);

  const tokenHash = await sha256Hex(token);
  if (!safeEqual(tokenHash, row.secret_hash)) {
    return json({ error: "Invalid device credentials" }, 403);
  }

  const parsed = await readJson(request, MAX_SNAPSHOT_BYTES);
  if (parsed.error) return json({ error: parsed.error }, parsed.status);

  const now = new Date().toISOString();
  const snapshotJson = JSON.stringify(parsed.value);
  await env.DB.prepare(
    "UPDATE devices SET snapshot_json = ?, updated_at = ?, last_seen_at = ? WHERE id = ?"
  )
    .bind(snapshotJson, now, now, deviceId)
    .run();

  return json({ ok: true, receivedAt: now });
}

async function viewDevice(env, rawCode) {
  const code = normalizeCode(decodeURIComponent(rawCode));
  if (code.length !== 8) return json({ error: "Enter the 8-character pairing code." }, 400);

  const selectSql =
    "SELECT id, pairing_code, name, model, platform, app_version, created_at, updated_at, last_seen_at, snapshot_json " +
    "FROM devices WHERE pairing_code = ?";
  const row = await env.DB.prepare(selectSql)
    .bind(code)
    .first();
  if (!row) return json({ error: "No phone is paired with that code." }, 404);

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
  });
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
