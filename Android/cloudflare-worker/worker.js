/**
 * DriftSchedule Bidirectional Share & Long-Term Sync Relay
 * Supports Cloudflare Workers + Supabase Postgres (when SUPABASE_URL & SUPABASE_SERVICE_ROLE_KEY are set)
 * with automatic fallback to Cloudflare KV (`SCHEDULE_KV`).
 *
 * Mountable at root (`/*`) or under `/api/drift/*`.
 *
 * Bidirectional Pairing & Sync Endpoints:
 *   POST   /share               -> Initiator A uploads schedule + device_id; allocates 6-char `invite_code`
 *                                  AND bound 8-char `sync_code` (status='pending'); returns both to A.
 *   POST   /share/:code         -> Joiner B redeems 6-char `invite_code` with B's `device_id` (+ optional B schedule).
 *                                  Binds B to joiner slot, updates status='paired', returns `sync_code` + A's schedule.
 *   GET    /share/:code         -> Legacy 1-way fetch (still supported; also returns X-Sync-Code header).
 *   PUT    /sync/:syncId        -> Pushes caller's own schedule into caller's dedicated slot (initiator OR joiner)
 *                                  identified by `X-Device-Id` (or body.device_id). Never overwrites the other slot!
 *                                  (Also backward-compatible with legacy `X-Write-Token` single-slot mode.)
 *   GET    /sync/:syncId        -> With `?device_id=...` (or `X-Device-Id`): returns `{ sync_code, status,
 *                                  partner_updated_at, partner_schedule }` (always the OTHER party's slot!).
 *                                  Supports `?since=<ms>` returning 304 Not Modified when paired & unchanged.
 *                                  Without `device_id`: legacy raw initiator schedule response.
 *   DELETE /sync/:syncId        -> Deletes sync channel if X-Device-Id matches initiator/joiner or X-Write-Token matches.
 */

const ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // Excludes 0/O/1/I
const INVITE_LENGTH = 6;
const SYNC_LENGTH = 8;
const MAX_BYTES = 200 * 1024; // 200 KB
const SHARE_TTL_SECONDS = 86400; // 24 hours
const SYNC_TTL_SECONDS = 180 * 86400; // 180 days
const CODE_REGEX = /^[A-HJ-NP-Z2-9]{6}$/;
const SYNC_ID_REGEX = /^[A-HJ-NP-Z2-9]{8}$/;

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, X-Write-Token, X-Device-Id",
  "Access-Control-Expose-Headers": "X-Updated-At, X-Sync-Code, X-Pair-Status",
};

function jsonResponse(body, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      ...CORS_HEADERS,
      ...extraHeaders,
    },
  });
}

function generateCode(length) {
  const bytes = new Uint8Array(length);
  crypto.getRandomValues(bytes);
  let out = "";
  for (let i = 0; i < length; i++) {
    out += ALPHABET[bytes[i] % ALPHABET.length];
  }
  return out;
}

function validateScheduleObject(obj) {
  if (!obj || typeof obj !== "object" || Array.isArray(obj) || !Array.isArray(obj.courses)) {
    return { ok: false, status: 400, error: "Invalid schedule JSON schema (missing courses array)" };
  }
  const serialized = JSON.stringify(obj);
  const byteLength = new TextEncoder().encode(serialized).byteLength;
  if (byteLength === 0 || byteLength > MAX_BYTES) {
    return { ok: false, status: 413, error: "Payload must be non-empty and <= 200KB" };
  }
  return { ok: true, obj, rawText: serialized };
}

function parseScheduleFromRawText(rawText) {
  const byteLength = new TextEncoder().encode(rawText).byteLength;
  if (byteLength === 0 || byteLength > MAX_BYTES) {
    return { ok: false, status: 413, error: "Payload must be non-empty and <= 200KB" };
  }
  let parsed;
  try {
    parsed = JSON.parse(rawText);
  } catch (_) {
    return { ok: false, status: 400, error: "Invalid JSON body" };
  }
  return validateScheduleObject(parsed);
}

/**
 * Accepts either:
 *   1) Envelope: { device_id?, schedule: {...} | "..." }
 *   2) Legacy raw schedule JSON: { courses: [...] } with optional X-Device-Id header
 */
function parseUploadBody(rawText, headerDeviceId) {
  const byteLength = new TextEncoder().encode(rawText).byteLength;
  if (byteLength > MAX_BYTES + 4096) {
    return { ok: false, status: 413, error: "Payload must be <= 200KB" };
  }
  let parsed;
  try {
    parsed = JSON.parse(rawText);
  } catch (_) {
    return { ok: false, status: 400, error: "Invalid JSON body" };
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return { ok: false, status: 400, error: "Invalid JSON object" };
  }

  const deviceId = String(parsed.device_id || parsed.deviceId || headerDeviceId || "").trim().slice(0, 128);

  if (parsed.schedule !== undefined && parsed.schedule !== null) {
    const schedObj = typeof parsed.schedule === "string"
      ? (() => { try { return JSON.parse(parsed.schedule); } catch (_) { return null; } })()
      : parsed.schedule;
    const check = validateScheduleObject(schedObj);
    if (!check.ok) return check;
    return { ok: true, deviceId, scheduleObj: check.obj, scheduleRaw: check.rawText };
  }

  if (Array.isArray(parsed.courses)) {
    const check = validateScheduleObject(parsed);
    if (!check.ok) return check;
    return { ok: true, deviceId, scheduleObj: check.obj, scheduleRaw: check.rawText };
  }

  return { ok: true, deviceId, scheduleObj: null, scheduleRaw: null };
}

// --- Storage Abstraction (Supabase Postgres REST or Cloudflare KV) ---

class StorageAdapter {
  constructor(env) {
    this.env = env;
    this.supabaseUrl = (env.SUPABASE_URL || "").replace(/\/+$/, "");
    this.supabaseKey = env.SUPABASE_SERVICE_ROLE_KEY || env.SUPABASE_KEY || "";
    this.useSupabase = Boolean(this.supabaseUrl && this.supabaseKey);
  }

  async sbFetch(path, options = {}) {
    const res = await fetch(`${this.supabaseUrl}/rest/v1/${path}`, {
      ...options,
      headers: {
        apikey: this.supabaseKey,
        Authorization: `Bearer ${this.supabaseKey}`,
        "Content-Type": "application/json",
        ...(options.headers || {}),
      },
    });
    return res;
  }

  async getChannel(syncCode) {
    if (this.useSupabase) {
      const res = await this.sbFetch(
        `drift_sync_channels?sync_code=eq.${encodeURIComponent(syncCode)}&select=*&limit=1`
      );
      if (!res.ok) throw new Error(`Supabase getChannel HTTP ${res.status}`);
      const rows = await res.json();
      if (!Array.isArray(rows) || rows.length === 0) return null;
      const row = rows[0];
      if (row.expires_at && new Date(row.expires_at).getTime() < Date.now()) {
        return null;
      }
      return {
        sync_code: row.sync_code,
        status: row.status || "pending",
        initiator_device_id: row.initiator_device_id || "",
        initiator_schedule: row.initiator_schedule || null,
        initiator_updated_at: Number(row.initiator_updated_at) || 0,
        joiner_device_id: row.joiner_device_id || "",
        joiner_schedule: row.joiner_schedule || null,
        joiner_updated_at: Number(row.joiner_updated_at) || 0,
        write_token: row.write_token || "",
      };
    }

    const raw = await this.env.SCHEDULE_KV.get("sync:" + syncCode);
    if (raw === null) return null;
    const parsed = JSON.parse(raw);
    // Migrate legacy single-slot KV record transparently in memory
    if (parsed.schedule !== undefined && parsed.initiator_schedule === undefined) {
      let schedObj = null;
      try {
        schedObj = typeof parsed.schedule === "string" ? JSON.parse(parsed.schedule) : parsed.schedule;
      } catch (_) {}
      return {
        sync_code: syncCode,
        status: "pending",
        initiator_device_id: parsed.initiator_device_id || "",
        initiator_schedule: schedObj,
        initiator_updated_at: Number(parsed.updatedAt) || 0,
        joiner_device_id: "",
        joiner_schedule: null,
        joiner_updated_at: 0,
        write_token: parsed.writeToken || "",
      };
    }
    return parsed;
  }

  async saveChannel(channel) {
    const expiresAtIso = new Date(Date.now() + SYNC_TTL_SECONDS * 1000).toISOString();
    if (this.useSupabase) {
      const payload = {
        sync_code: channel.sync_code,
        status: channel.status,
        initiator_device_id: channel.initiator_device_id || "",
        initiator_schedule: channel.initiator_schedule || null,
        initiator_updated_at: channel.initiator_updated_at || 0,
        joiner_device_id: channel.joiner_device_id || null,
        joiner_schedule: channel.joiner_schedule || null,
        joiner_updated_at: channel.joiner_updated_at || 0,
        write_token: channel.write_token || null,
        expires_at: expiresAtIso,
      };
      const res = await this.sbFetch("drift_sync_channels?on_conflict=sync_code", {
        method: "POST",
        headers: { Prefer: "resolution=merge-duplicates,return=minimal" },
        body: JSON.stringify(payload),
      });
      if (!res.ok) throw new Error(`Supabase saveChannel HTTP ${res.status}`);
      return;
    }

    await this.env.SCHEDULE_KV.put("sync:" + channel.sync_code, JSON.stringify(channel), {
      expirationTtl: SYNC_TTL_SECONDS,
    });
  }

  async deleteChannel(syncCode) {
    if (this.useSupabase) {
      await this.sbFetch(`drift_sync_channels?sync_code=eq.${encodeURIComponent(syncCode)}`, {
        method: "DELETE",
      });
      return;
    }
    await this.env.SCHEDULE_KV.delete("sync:" + syncCode);
  }

  async getInvite(inviteCode) {
    if (this.useSupabase) {
      const res = await this.sbFetch(
        `drift_invite_codes?invite_code=eq.${encodeURIComponent(inviteCode)}&select=*&limit=1`
      );
      if (!res.ok) throw new Error(`Supabase getInvite HTTP ${res.status}`);
      const rows = await res.json();
      if (!Array.isArray(rows) || rows.length === 0) return null;
      const row = rows[0];
      if (row.expires_at && new Date(row.expires_at).getTime() < Date.now()) {
        return null;
      }
      return { invite_code: row.invite_code, sync_code: row.sync_code };
    }

    const raw = await this.env.SCHEDULE_KV.get("invite:" + inviteCode);
    if (raw !== null) {
      return JSON.parse(raw);
    }
    // Legacy invite key fallback
    const legacyRaw = await this.env.SCHEDULE_KV.get(inviteCode);
    if (legacyRaw !== null) {
      return { invite_code: inviteCode, sync_code: null, legacy_schedule_raw: legacyRaw };
    }
    return null;
  }

  async saveInvite(inviteCode, syncCode) {
    const expiresAtIso = new Date(Date.now() + SHARE_TTL_SECONDS * 1000).toISOString();
    if (this.useSupabase) {
      const res = await this.sbFetch("drift_invite_codes?on_conflict=invite_code", {
        method: "POST",
        headers: { Prefer: "resolution=merge-duplicates,return=minimal" },
        body: JSON.stringify({
          invite_code: inviteCode,
          sync_code: syncCode,
          expires_at: expiresAtIso,
        }),
      });
      if (!res.ok) throw new Error(`Supabase saveInvite HTTP ${res.status}`);
      return;
    }

    await this.env.SCHEDULE_KV.put(
      "invite:" + inviteCode,
      JSON.stringify({ invite_code: inviteCode, sync_code: syncCode }),
      { expirationTtl: SHARE_TTL_SECONDS }
    );
  }
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const storage = new StorageAdapter(env || {});
    if (!storage.useSupabase && (!env || !env.SCHEDULE_KV)) {
      return jsonResponse({ error: "Neither Supabase nor SCHEDULE_KV is configured" }, 500);
    }

    const url = new URL(request.url);
    const pathname = url.pathname
      .replace(/^\/api\/drift(?=\/|$)/, "")
      .replace(/\/+$/, "");
    const headerDeviceId = (request.headers.get("X-Device-Id") || "").trim().slice(0, 128);

    // =========================================================================
    // 1. POST /share  (Initiator A creates 6-char invite_code + bound 8-char sync_code)
    // =========================================================================
    if (request.method === "POST" && pathname === "/share") {
      const rawText = await request.text();
      const parsed = parseUploadBody(rawText, headerDeviceId);
      if (!parsed.ok) return jsonResponse({ error: parsed.error }, parsed.status);
      if (!parsed.scheduleObj) {
        return jsonResponse({ error: "Missing schedule payload" }, 400);
      }

      const initiatorDeviceId = parsed.deviceId || `anon_${generateCode(12)}`;

      // Allocate unique 8-char sync_code
      let syncCode = "";
      for (let attempt = 0; attempt < 5; attempt++) {
        const candidate = generateCode(SYNC_LENGTH);
        const existing = await storage.getChannel(candidate);
        if (existing === null) {
          syncCode = candidate;
          break;
        }
      }
      if (!syncCode) {
        return jsonResponse({ error: "Unable to allocate sync_code, please retry" }, 503);
      }

      // Allocate unique 6-char invite_code
      let inviteCode = "";
      for (let attempt = 0; attempt < 5; attempt++) {
        const candidate = generateCode(INVITE_LENGTH);
        const existing = await storage.getInvite(candidate);
        if (existing === null) {
          inviteCode = candidate;
          break;
        }
      }
      if (!inviteCode) {
        return jsonResponse({ error: "Unable to allocate invite_code, please retry" }, 503);
      }

      const now = Date.now();
      await storage.saveChannel({
        sync_code: syncCode,
        status: "pending",
        initiator_device_id: initiatorDeviceId,
        initiator_schedule: parsed.scheduleObj,
        initiator_updated_at: now,
        joiner_device_id: "",
        joiner_schedule: null,
        joiner_updated_at: 0,
        write_token: "",
      });
      await storage.saveInvite(inviteCode, syncCode);

      return jsonResponse(
        {
          code: inviteCode,
          invite_code: inviteCode,
          sync_code: syncCode,
          syncId: syncCode,
          status: "pending",
          expiresIn: SHARE_TTL_SECONDS,
        },
        200,
        { "X-Sync-Code": syncCode, "X-Pair-Status": "pending" }
      );
    }

    // =========================================================================
    // 2. POST /share/:code (Joiner B redeems 6-char invite_code + uploads B's schedule)
    // =========================================================================
    if (request.method === "POST" && pathname.startsWith("/share/")) {
      const codePart = pathname.slice("/share/".length).split("/")[0].toUpperCase();
      if (!CODE_REGEX.test(codePart)) {
        return jsonResponse({ error: "Invalid 6-character invite code" }, 400);
      }
      const invite = await storage.getInvite(codePart);
      if (!invite) {
        return jsonResponse({ error: "Invite code not found or expired" }, 404);
      }
      if (!invite.sync_code && invite.legacy_schedule_raw) {
        // Legacy KV invite without bound sync_code
        return jsonResponse({
          sync_code: "",
          status: "legacy",
          partner_schedule: JSON.parse(invite.legacy_schedule_raw),
          partner_updated_at: Date.now(),
        });
      }

      const channel = await storage.getChannel(invite.sync_code);
      if (!channel || !channel.initiator_schedule) {
        return jsonResponse({ error: "Paired sync channel not found or expired" }, 404);
      }

      const rawText = await request.text();
      const parsed = rawText.trim()
        ? parseUploadBody(rawText, headerDeviceId)
        : { ok: true, deviceId: headerDeviceId, scheduleObj: null, scheduleRaw: null };
      if (!parsed.ok) return jsonResponse({ error: parsed.error }, parsed.status);

      const joinerDeviceId = parsed.deviceId || `join_${generateCode(12)}`;
      if (
        channel.joiner_device_id &&
        channel.joiner_device_id !== joinerDeviceId &&
        channel.initiator_device_id !== joinerDeviceId
      ) {
        return jsonResponse({ error: "Invite code has already been redeemed by another device" }, 409);
      }

      const now = Date.now();
      if (joinerDeviceId !== channel.initiator_device_id) {
        channel.joiner_device_id = joinerDeviceId;
        if (parsed.scheduleObj) {
          channel.joiner_schedule = parsed.scheduleObj;
          channel.joiner_updated_at = now;
        }
        channel.status = "paired";
        await storage.saveChannel(channel);
      }

      return jsonResponse(
        {
          sync_code: channel.sync_code,
          syncId: channel.sync_code,
          status: channel.status,
          partner_schedule: channel.initiator_schedule,
          partner_updated_at: channel.initiator_updated_at || now,
          updatedAt: channel.initiator_updated_at || now,
        },
        200,
        {
          "X-Sync-Code": channel.sync_code,
          "X-Pair-Status": channel.status,
          "X-Updated-At": String(channel.initiator_updated_at || now),
        }
      );
    }

    // =========================================================================
    // 3. GET /share/:code (Legacy 1-way fetch; also exposes X-Sync-Code header)
    // =========================================================================
    if (request.method === "GET" && pathname.startsWith("/share/")) {
      const code = pathname.slice("/share/".length).toUpperCase();
      if (!CODE_REGEX.test(code)) {
        return jsonResponse({ error: "Invalid 6-character code" }, 400);
      }
      const invite = await storage.getInvite(code);
      if (!invite) {
        return jsonResponse({ error: "Invite code not found or expired" }, 404);
      }
      if (!invite.sync_code && invite.legacy_schedule_raw) {
        return new Response(invite.legacy_schedule_raw, {
          status: 200,
          headers: {
            "Content-Type": "application/json; charset=utf-8",
            "Cache-Control": "no-store",
            ...CORS_HEADERS,
          },
        });
      }
      const channel = await storage.getChannel(invite.sync_code);
      if (!channel || !channel.initiator_schedule) {
        return jsonResponse({ error: "Invite code not found or expired" }, 404);
      }
      return new Response(JSON.stringify(channel.initiator_schedule), {
        status: 200,
        headers: {
          "Content-Type": "application/json; charset=utf-8",
          "Cache-Control": "no-store",
          "X-Sync-Code": channel.sync_code,
          "X-Pair-Status": channel.status,
          ...CORS_HEADERS,
        },
      });
    }

    // =========================================================================
    // 4. /sync/:syncId  (Dual-slot bidirectional sync + legacy 1-way compat)
    // =========================================================================
    if (pathname.startsWith("/sync/")) {
      const syncId = pathname.slice("/sync/".length).toUpperCase();
      if (!SYNC_ID_REGEX.test(syncId)) {
        return jsonResponse({ error: "Invalid 8-character syncId" }, 400);
      }

      // --- PUT /sync/:syncId ---
      if (request.method === "PUT") {
        const rawText = await request.text();
        const writeToken = (request.headers.get("X-Write-Token") || "").trim();
        const parsed = parseUploadBody(rawText, headerDeviceId);
        if (!parsed.ok) return jsonResponse({ error: parsed.error }, parsed.status);
        if (!parsed.scheduleObj) {
          return jsonResponse({ error: "Missing schedule payload" }, 400);
        }

        const deviceId = parsed.deviceId;
        const existing = await storage.getChannel(syncId);
        const now = Date.now();

        // Dual-slot mode when device_id is provided
        if (deviceId) {
          if (!existing) {
            const newChannel = {
              sync_code: syncId,
              status: "pending",
              initiator_device_id: deviceId,
              initiator_schedule: parsed.scheduleObj,
              initiator_updated_at: now,
              joiner_device_id: "",
              joiner_schedule: null,
              joiner_updated_at: 0,
              write_token: writeToken,
            };
            await storage.saveChannel(newChannel);
            return jsonResponse({
              syncId,
              sync_code: syncId,
              status: "pending",
              role: "initiator",
              updatedAt: now,
              expiresIn: SYNC_TTL_SECONDS,
            });
          }

          if (existing.initiator_device_id === deviceId || (!existing.initiator_device_id && existing.write_token === writeToken)) {
            existing.initiator_device_id = deviceId;
            existing.initiator_schedule = parsed.scheduleObj;
            existing.initiator_updated_at = now;
            if (writeToken) existing.write_token = writeToken;
            await storage.saveChannel(existing);
            return jsonResponse({
              syncId,
              sync_code: syncId,
              status: existing.status,
              role: "initiator",
              updatedAt: now,
              expiresIn: SYNC_TTL_SECONDS,
            });
          }

          if (!existing.joiner_device_id || existing.joiner_device_id === deviceId) {
            existing.joiner_device_id = deviceId;
            existing.joiner_schedule = parsed.scheduleObj;
            existing.joiner_updated_at = now;
            existing.status = "paired";
            await storage.saveChannel(existing);
            return jsonResponse({
              syncId,
              sync_code: syncId,
              status: "paired",
              role: "joiner",
              updatedAt: now,
              expiresIn: SYNC_TTL_SECONDS,
            });
          }

          return jsonResponse({ error: "Forbidden: sync channel already paired to two devices" }, 403);
        }

        // Legacy single-slot mode (X-Write-Token only, no device_id)
        if (writeToken.length < 16 || writeToken.length > 128) {
          return jsonResponse({ error: "Missing X-Device-Id or valid X-Write-Token" }, 401);
        }
        if (existing && existing.write_token && existing.write_token !== writeToken) {
          return jsonResponse({ error: "Forbidden: write token mismatch" }, 403);
        }
        const updatedChannel = existing || {
          sync_code: syncId,
          status: "pending",
          initiator_device_id: "",
          initiator_schedule: null,
          initiator_updated_at: 0,
          joiner_device_id: "",
          joiner_schedule: null,
          joiner_updated_at: 0,
          write_token: writeToken,
        };
        updatedChannel.initiator_schedule = parsed.scheduleObj;
        updatedChannel.initiator_updated_at = now;
        updatedChannel.write_token = writeToken;
        await storage.saveChannel(updatedChannel);
        return jsonResponse({ syncId, sync_code: syncId, updatedAt: now, expiresIn: SYNC_TTL_SECONDS }, 200);
      }

      // --- GET /sync/:syncId ---
      if (request.method === "GET") {
        const channel = await storage.getChannel(syncId);
        if (!channel) {
          return jsonResponse({ error: "Sync channel not found or stopped" }, 404);
        }

        const queryDeviceId = (url.searchParams.get("device_id") || headerDeviceId || "").trim();
        const sinceParam = url.searchParams.get("since");
        const sinceMs = sinceParam !== null && sinceParam !== "" ? Number(sinceParam) : 0;

        // Dual-slot paired query mode: return status + the OTHER party's schedule
        if (queryDeviceId) {
          let partnerSchedule = null;
          let partnerUpdatedAt = 0;

          if (channel.initiator_device_id && queryDeviceId === channel.initiator_device_id) {
            // Caller is A (initiator) -> return B's (joiner's) schedule
            partnerSchedule = channel.joiner_schedule || null;
            partnerUpdatedAt = Number(channel.joiner_updated_at) || 0;
          } else {
            // Caller is B (joiner, or a new B inspecting an 8-char sync_code) -> return A's schedule
            partnerSchedule = channel.initiator_schedule || null;
            partnerUpdatedAt = Number(channel.initiator_updated_at) || 0;
          }

          if (
            partnerSchedule &&
            Number.isFinite(sinceMs) &&
            sinceMs > 0 &&
            sinceMs >= partnerUpdatedAt &&
            partnerUpdatedAt > 0
          ) {
            return new Response(null, {
              status: 304,
              headers: {
                "Cache-Control": "no-store",
                "X-Updated-At": String(partnerUpdatedAt),
                "X-Pair-Status": channel.status,
                ...CORS_HEADERS,
              },
            });
          }

          return jsonResponse(
            {
              sync_code: channel.sync_code,
              status: channel.status,
              partner_updated_at: partnerUpdatedAt,
              partner_schedule: partnerSchedule,
            },
            200,
            {
              "X-Updated-At": String(partnerUpdatedAt),
              "X-Pair-Status": channel.status,
            }
          );
        }

        // Legacy GET mode (no device_id): return initiator raw schedule
        const updatedAt = Number(channel.initiator_updated_at) || 0;
        if (Number.isFinite(sinceMs) && sinceMs > 0 && sinceMs >= updatedAt && updatedAt > 0) {
          return new Response(null, {
            status: 304,
            headers: {
              "Cache-Control": "no-store",
              "X-Updated-At": String(updatedAt),
              ...CORS_HEADERS,
            },
          });
        }
        if (!channel.initiator_schedule) {
          return jsonResponse({ error: "Sync channel not found or stopped" }, 404);
        }
        return new Response(JSON.stringify(channel.initiator_schedule), {
          status: 200,
          headers: {
            "Content-Type": "application/json; charset=utf-8",
            "Cache-Control": "no-store",
            "X-Updated-At": String(updatedAt),
            ...CORS_HEADERS,
          },
        });
      }

      // --- DELETE /sync/:syncId ---
      if (request.method === "DELETE") {
        const writeToken = (request.headers.get("X-Write-Token") || "").trim();
        const existing = await storage.getChannel(syncId);
        if (!existing) {
          return jsonResponse({ deleted: true }, 200);
        }
        const authorizedByDevice =
          headerDeviceId &&
          (headerDeviceId === existing.initiator_device_id || headerDeviceId === existing.joiner_device_id);
        const authorizedByToken =
          writeToken.length >= 16 && existing.write_token && writeToken === existing.write_token;

        if (!authorizedByDevice && !authorizedByToken) {
          return jsonResponse({ error: "Forbidden: unauthorized delete" }, 403);
        }
        await storage.deleteChannel(syncId);
        return jsonResponse({ deleted: true }, 200);
      }

      return jsonResponse({ error: "Method Not Allowed" }, 405);
    }

    return jsonResponse({ error: "Not Found" }, 404);
  },
};
