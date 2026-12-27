// Savanna push sender. Runs on a schedule (see supabase/push_foundation.sql).
// Takes due rows from push_outbox, respects user preferences, sends through FCM HTTP v1.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const PUSH_SECRET = Deno.env.get("PUSH_FUNCTION_SECRET") ?? "";
const SERVICE_ACCOUNT = Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "";

const db = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false } });
const BATCH = 50;
const MAX_ATTEMPTS = 5;

// notification kind -> preference column
const CATEGORY: Record<string, string> = {
  message: "chat_notifications",
  reaction: "like_notifications",
  comment: "comment_notifications",
  request: "marketplace_notifications",
  offer: "marketplace_notifications",
  order: "marketplace_notifications",
  verification: "verification_notifications",
  referral: "referral_notifications",
  payment: "payment_notifications",
  system: "system_notifications",
};

function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

// ---------- Google OAuth for FCM (service account -> access token) ----------
let cachedToken: { value: string; exp: number } | null = null;

function b64url(input: ArrayBuffer | string): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : new Uint8Array(input);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function accessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.exp - 60 > now) return cachedToken.value;
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claim}`));
  const jwt = `${header}.${claim}.${b64url(sig)}`;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }),
  });
  if (!res.ok) throw new Error(`google auth ${res.status}`);
  const j = await res.json();
  cachedToken = { value: j.access_token, exp: now + (j.expires_in ?? 3600) };
  return cachedToken.value;
}

// ---------- Safe message text (never full chat messages or private data) ----------
function compose(kind: string, actor: string | null, title: string | null, body: string | null) {
  const who = actor ?? "Someone";
  const t = title?.trim();
  if (t) return { title: t, body: (body ?? "").slice(0, 120) };
  switch (kind) {
    case "message": return { title: "Savanna", body: `${who} sent you a message` };
    case "reaction": return { title: "Savanna", body: `${who} liked your listing` };
    case "comment": return { title: "Savanna", body: `${who} commented on your listing` };
    case "request": return { title: "A buyer wants something you sell", body: (body ?? "Open Savanna to see it").slice(0, 100) };
    case "offer": return { title: "New offer", body: `${who} sent you an offer` };
    case "order": return { title: "Order update", body: "There is an update on your order" };
    default: return { title: "Savanna", body: "You have a new notification" };
  }
}

type SendResult = "ok" | "dead" | "retry";

async function sendOne(
  projectId: string, token: string, accessTok: string,
  msg: { title: string; body: string }, data: Record<string, string>,
): Promise<SendResult> {
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`, {
    method: "POST",
    headers: { Authorization: `Bearer ${accessTok}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      message: {
        token,
        notification: { title: msg.title, body: msg.body },
        data,
        android: { priority: "HIGH", notification: { channel_id: "savanna_default" } },
      },
    }),
  });
  if (res.ok) return "ok";
  let code = "";
  try {
    const j = await res.json();
    code = j?.error?.details?.find?.((d: { errorCode?: string }) => d.errorCode)?.errorCode ?? j?.error?.status ?? "";
  } catch (_) { /* ignore */ }
  if (res.status === 404 || code === "UNREGISTERED" || code === "INVALID_ARGUMENT") return "dead";
  return "retry"; // 401/403/429/5xx and anything unknown: try again later
}

async function processRow(
  row: { id: number; notification_id: string; attempts: number },
  sa: { client_email: string; private_key: string; project_id: string },
) {
  const finish = (status: string, err: string | null = null) =>
    db.from("push_outbox").update({ status, last_error: err, processed_at: new Date().toISOString() }).eq("id", row.id);
  const retryLater = (err: string) => {
    if (row.attempts >= MAX_ATTEMPTS) return finish("failed", err);
    const delay = Math.min(30 * 2 ** row.attempts, 3600);
    return db.from("push_outbox").update({
      last_error: err, next_attempt_at: new Date(Date.now() + delay * 1000).toISOString(),
    }).eq("id", row.id);
  };

  const { data: n } = await db.from("notifications")
    .select("id, user_id, actor_id, kind, title, body, listing_id, conversation_id, request_id")
    .eq("id", row.notification_id).maybeSingle();
  if (!n) return finish("skipped", "notification gone");

  const { data: prefs } = await db.from("notification_preferences").select("*").eq("user_id", n.user_id).maybeSingle();
  if (prefs && prefs.push_enabled === false) return finish("skipped", "push off");
  const col = CATEGORY[n.kind];
  if (prefs && col && prefs[col] === false) return finish("skipped", "category off");

  const { data: devices } = await db.from("user_devices")
    .select("id, fcm_token").eq("user_id", n.user_id).eq("is_active", true);
  if (!devices || devices.length === 0) return finish("skipped", "no devices");

  let actor: string | null = null;
  if (n.actor_id) {
    const { data: p } = await db.from("profiles").select("full_name, business_name").eq("id", n.actor_id).maybeSingle();
    actor = (p?.business_name?.trim() || p?.full_name?.trim() || null);
  }
  const msg = compose(n.kind, actor, n.title, n.body);
  const data: Record<string, string> = { notification_id: n.id, kind: n.kind };
  if (n.listing_id) data.listing_id = n.listing_id;
  if (n.conversation_id) data.conversation_id = n.conversation_id;
  if (n.request_id) data.request_id = n.request_id;

  let tok: string;
  try { tok = await accessToken(sa); } catch (e) { return retryLater(String(e)); }

  let sent = 0, temporary = 0;
  for (const d of devices) {
    const r = await sendOne(sa.project_id, d.fcm_token, tok, msg, data);
    if (r === "ok") sent++;
    else if (r === "dead") await db.from("user_devices").update({ is_active: false, updated_at: new Date().toISOString() }).eq("id", d.id);
    else temporary++;
  }
  if (temporary > 0 && sent === 0) return retryLater("temporary FCM failure");
  return finish(sent > 0 ? "sent" : "skipped", sent > 0 ? null : "all tokens invalid");
}

Deno.serve(async (req) => {
  // Only our scheduler (which knows the secret) may trigger sending.
  if (!PUSH_SECRET || !safeEqual(req.headers.get("x-push-secret") ?? "", PUSH_SECRET)) {
    return new Response("unauthorized", { status: 401 });
  }
  let sa;
  try { sa = JSON.parse(SERVICE_ACCOUNT); } catch (_) {
    return new Response("firebase credentials not configured", { status: 500 });
  }

  const nowIso = new Date().toISOString();
  const { data: due } = await db.from("push_outbox").select("id, notification_id, attempts")
    .eq("status", "pending").lte("next_attempt_at", nowIso).order("id").limit(BATCH);

  let handled = 0;
  for (const r of due ?? []) {
    // Claim the row (lease for 2 minutes) so two overlapping runs never send twice.
    const lease = new Date(Date.now() + 120_000).toISOString();
    const { data: claimed } = await db.from("push_outbox")
      .update({ attempts: r.attempts + 1, next_attempt_at: lease })
      .eq("id", r.id).eq("status", "pending").lte("next_attempt_at", nowIso).select("id").maybeSingle();
    if (!claimed) continue;
    try {
      await processRow({ id: r.id, notification_id: r.notification_id, attempts: r.attempts + 1 }, sa);
    } catch (e) {
      await db.from("push_outbox").update({ last_error: String(e).slice(0, 300) }).eq("id", r.id);
    }
    handled++;
  }
  return new Response(JSON.stringify({ handled }), { headers: { "Content-Type": "application/json" } });
});
