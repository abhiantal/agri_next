// ================================================================
// FILE: supabase/functions/_shared/fcm.ts
// Shared FCM helpers used by send-notification and task-scheduler.
// STATUS: fully working — no functional changes needed here. The bugs
// were in how callers used image_url/title, not in this file itself.
// ================================================================

import { timingSafeEqual } from "node:crypto";

export interface NotificationPayload {
  id?: string;
  user_id: string;
  type: string;
  title: string;
  body: string;
  data?: Record<string, string>;
  target_id?: string;
  image_url?: string;
  channel_id?: string;
  badge_count?: number;
  icon?: string;
}

interface ServiceAccount {
  project_id: string;
  private_key: string;
  client_email: string;
}

// ── Logging ──────────────────────────────────────────────────────
export function log(message: string, ...args: unknown[]) {
  console.log(`[FCM] ${message}`, ...args);
}
export function logError(message: string, error: unknown) {
  console.error(`[FCM ERROR] ${message}`, error);
}

async function constantTimeEqual(a: string, b: string): Promise<boolean> {
  const enc = new TextEncoder();
  const [da, db] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(a)),
    crypto.subtle.digest("SHA-256", enc.encode(b)),
  ]);
  return timingSafeEqual(new Uint8Array(da), new Uint8Array(db));
}

export async function isAuthorizedServiceRole(req: Request): Promise<boolean> {
  const authHeader = req.headers.get("authorization") ?? req.headers.get("Authorization") ?? "";
  const token = authHeader.startsWith("Bearer ") ? authHeader.slice(7).trim() : "";
  if (!token) return false;

  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (serviceKey && (await constantTimeEqual(token, serviceKey))) {
    return true;
  }

  // Fallback for gateway-verified JWT requests (deployed with --verify-jwt):
  // Ensure the caller claim role is strictly service_role (never authenticated/anon).
  const parts = token.split(".");
  if (parts.length === 3) {
    try {
      const b64 = parts[1].replace(/-/g, "+").replace(/_/g, "/");
      const padded = b64.padEnd(Math.ceil(b64.length / 4) * 4, "=");
      const claims = JSON.parse(atob(padded)) as { role?: string };
      return claims.role === "service_role";
    } catch {
      return false;
    }
  }
  return false;
}

// ── Service account from Supabase Secret (Base64) ───────────────
function getServiceAccount(): ServiceAccount {
  const base64Key = Deno.env.get("FCM_SERVICE_ACCOUNT_KEY");
  if (!base64Key) throw new Error("FCM_SERVICE_ACCOUNT_KEY not set");
  try {
    const raw = atob(base64Key).replace(/^\uFEFF/, "").trim();
    const sa = JSON.parse(raw) as ServiceAccount;
    if (!sa.project_id || !sa.private_key || !sa.client_email) {
      throw new Error("Service account missing required fields");
    }
    return sa;
  } catch (e) {
    throw new Error(`Failed to parse service account: ${(e as Error).message}`);
  }
}

// ── OAuth 2.0 token — cached ──────────────────────────────────────
let cachedToken: { token: string; expiresAt: number } | null = null;

export async function getAccessToken(): Promise<string> {
  if (cachedToken && cachedToken.expiresAt > Date.now() + 5 * 60 * 1000) {
    return cachedToken.token;
  }

  const sa = getServiceAccount();
  const now = Math.floor(Date.now() / 1000);

  const jwt = await signJWT(
    { alg: "RS256", typ: "JWT" },
    {
      iss: sa.client_email,
      sub: sa.client_email,
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
    },
    sa.private_key
  );

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });

  if (!res.ok) throw new Error(`OAuth token failed: ${await res.text()}`);

  const data = await res.json() as { access_token: string; expires_in: number };
  cachedToken = {
    token: data.access_token,
    expiresAt: Date.now() + (data.expires_in - 300) * 1000,
  };
  log("OAuth token refreshed");
  return cachedToken.token;
}

// ── JWT signing ───────────────────────────────────────────────────
async function signJWT(header: object, payload: object, privateKey: string): Promise<string> {
  const enc = new TextEncoder();
  const h = b64u(JSON.stringify(header));
  const p = b64u(JSON.stringify(payload));
  const unsigned = `${h}.${p}`;

  const pem = privateKey
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s/g, "");

  const binary = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    binary,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );

  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, enc.encode(unsigned));
  return `${unsigned}.${b64u(String.fromCharCode(...new Uint8Array(sig)))}`;
}

function b64u(str: string): string {
  return btoa(str).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

// ── Channel mapping ───────────────────────────────────────────────
// Maps a notification `type` to an Android notification channel id.
// This is independent from any title text — channels get their own
// visible name/description in Android system settings (see
// NotificationChannels.channels in notification_types.dart), which is
// why we no longer also inject a "[Category]" prefix into the title.
export function getChannelId(type: string): string {
  if (type.startsWith("day_task_") || type.startsWith("weekly_task_")) return "tasks";
  if (type.startsWith("long_goal_")) return "long_goals";
  if (type.startsWith("bucket_")) return "bucket_list";
  if (type.startsWith("diary_")) return "diary";
  if (type.startsWith("chat_")) return "chats";
  if (type.startsWith("ai_")) return "ai_service";
  if (type.startsWith("competition_") || type === "leaderboard_top_100") return "competition";
  if (type.startsWith("mentorship_") || type.startsWith("mentee_") ||
    type === "expiry_warning" || type === "expired") return "mentoring";
  if (type.startsWith("dashboard_")) return "analytics";
  if (type === "social_new_reaction" || type === "like") return "likes";
  if (type === "social_new_follower" || type === "social_new_unfollower" || type === "follow") return "follows";
  if (type === "social_new_comment" || type === "social_new_reply" || type === "comment" || type === "reply") return "comments";
  if (type === "mention") return "mentions";
  if (type === "system_update" || type === "system_alert" ||
    type === "announcement" || type === "maintenance") return "system";
  if (type.startsWith("subscription_post_boost")) return "social";
  if (type.startsWith("subscription_streak_") || type.startsWith("subscription_referral_")) return "analytics";
  if (type.startsWith("subscription_")) return "system";
  return "default";
}

// ── Priority mapping ──────────────────────────────────────────────
export function getPriority(type: string): "high" | "normal" {
  const highTypes = [
    "day_task_reminder", "day_task_overdue", "day_task_started",
    "weekly_task_reminder", "weekly_task_started", "weekly_task_deadline",
    "long_goal_reminder", "long_goal_started", "long_goal_deadline",
    "bucket_morning_reminder", "bucket_deadline",
    "diary_evening_reminder", "diary_locked_soon",
    "chat_new_message", "chat_mention", "chat_invite_received",
    "competition_going_to_lose", "competition_won", "competition_lost",
    "mentorship_request", "system_alert",
  ];
  return highTypes.includes(type) ? "high" : "normal";
}

// ── Send single FCM message ───────────────────────────────────────
export async function sendFCMMessage(
  token: string,
  payload: NotificationPayload
): Promise<{ success: boolean; error?: string; message_id?: string }> {
  try {
    const sa = getServiceAccount();
    const accessToken = await getAccessToken();
    const channelId = payload.channel_id || getChannelId(payload.type);
    const priority = getPriority(payload.type);

    const notifId = payload.id ?? crypto.randomUUID();
    const resolvedTargetId = payload.target_id
      ?? payload.data?.target_id
      ?? payload.data?.targetId
      ?? payload.data?.task_id
      ?? payload.data?.taskId
      ?? payload.data?.bucket_id
      ?? payload.data?.goal_id
      ?? payload.data?.diary_id
      ?? "";

    // All data values MUST be strings for FCM data payload
    const stringData: Record<string, string> = {};
    if (payload.data) {
      for (const [k, v] of Object.entries(payload.data)) {
        stringData[k] = typeof v === "string" ? v : JSON.stringify(v);
      }
    }
    // Canonical notification fields MUST take precedence over arbitrary data keys
    stringData["id"] = notifId;
    stringData["notification_id"] = notifId;
    stringData["user_id"] = payload.user_id;
    stringData["userId"] = payload.user_id;
    stringData["type"] = payload.type;
    stringData["title"] = payload.title;
    stringData["body"] = payload.body;
    stringData["targetId"] = resolvedTargetId;
    stringData["target_id"] = resolvedTargetId;
    stringData["channelId"] = channelId;
    stringData["click_action"] = "FLUTTER_NOTIFICATION_CLICK";
    stringData["icon"] = payload.icon || "ic_notification";

    const isCoreAlarmEligible = /^(day_task_|weekly_task_|long_goal_|bucket_|diary_|dashboard_)/.test(payload.type);

    const message: any = {
      message: {
        token,
        data: stringData,
        android: {
          priority: "high",
          ttl: "3600s",
        },
        apns: {
          headers: {
            "apns-priority": priority === "high" ? "10" : "5",
            "apns-expiration": String(Math.floor(Date.now() / 1000) + 3600),
          },
          payload: {
            aps: {
              alert: { title: payload.title, body: payload.body },
              sound: priority === "high" ? "default" : undefined,
              badge: payload.badge_count ?? 1,
              "content-available": 1,
              ...(priority === "high"
                ? { "interruption-level": "time-sensitive" }
                : {}),
            },
          },
        },
      },
    };

    const isCallRelated = ['incoming_call', 'call_cancelled', 'call_ended'].includes(payload.type);
    if (!isCoreAlarmEligible && !isCallRelated) {
      message.message.notification = {
        title: payload.title,
        body: payload.body,
        ...(payload.image_url ? { image: payload.image_url } : {}),
      };
      message.message.android.notification = {
        icon: payload.icon || "ic_notification",
        color: "#2196F3",
        channel_id: channelId,
        tag: payload.type,
        click_action: "FLUTTER_NOTIFICATION_CLICK",
        sound: priority === "high" ? "default" : undefined,
        ...(payload.image_url ? { image: payload.image_url } : {}),
      };
      if (priority !== "high") {
        message.message.android.priority = "normal";
      }
    }

    const res = await fetch(
      `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${accessToken}`,
        },
        body: JSON.stringify(message),
      }
    );

    if (!res.ok) {
      const err = await res.json() as { error?: { status?: string; message?: string } };
      const code = err.error?.status ?? "UNKNOWN";
      const msg = err.error?.message ?? "Unknown";
      logError(`FCM send failed [${code}]`, msg);
      if (code === "UNREGISTERED" ||
        (code === "INVALID_ARGUMENT" && msg.includes("token"))) {
        return { success: false, error: "INVALID_TOKEN" };
      }
      return { success: false, error: `${code}: ${msg}` };
    }

    const result = await res.json() as { name: string };
    log("Sent:", result.name);
    return { success: true, message_id: result.name };
  } catch (e) {
    logError("sendFCMMessage exception", e);
    return { success: false, error: (e as Error).message };
  }
}

// ── Batch send ────────────────────────────────────────────────────
export async function sendBatchNotifications(
  tokens: Array<{ id: string; token: string; platform: string }>,
  payload: NotificationPayload,
  // deno-lint-ignore no-explicit-any
  supabase: any
): Promise<{ sent: number; failed: number; results: Array<unknown> }> {
  let sent = 0, failed = 0;

  const results = await Promise.all(
    tokens.map(async ({ id, token, platform }) => {
      const result = await sendFCMMessage(token, payload);
      if (result.success) {
        sent++;
        return { platform, success: true, message_id: result.message_id };
      } else {
        failed++;
        if (result.error === "INVALID_TOKEN") {
          await supabase.from("fcm_tokens").update({ is_active: false }).eq("id", id);
          log(`Deactivated invalid token id=${id}`);
        }
        return { platform, success: false, error: result.error };
      }
    })
  );

  return { sent, failed, results };
}

// ── Save to database ──────────────────────────────────────────────
// notification_info is a JSONB column shaped to match
// NotificationModel.fromSyncedTable() in Flutter: { type, title, body, data }.
export async function saveNotificationToDatabase(
  // deno-lint-ignore no-explicit-any
  supabase: any,
  payload: NotificationPayload,
  sent: number,
  _failed: number
): Promise<void> {
  try {
    const now = new Date().toISOString();
    const notifId = payload.id ?? crypto.randomUUID();
    const resolvedTargetId = payload.target_id
      ?? payload.data?.target_id
      ?? payload.data?.targetId
      ?? payload.data?.task_id
      ?? payload.data?.taskId
      ?? payload.data?.bucket_id
      ?? payload.data?.goal_id
      ?? payload.data?.diary_id
      ?? "";

    // In-app inbox (suppress transient VoIP call signals so they do not pollute inbox notifications)
    if (!['incoming_call', 'call_cancelled', 'call_ended'].includes(payload.type)) {
      await supabase.from("notifications").upsert({
        id: notifId,
        user_id: payload.user_id,
        type: payload.type,
        notification_info: {
          type: payload.type,
          title: payload.title,
          body: payload.body,
          data: {
            ...(payload.data ?? {}),
            id: notifId,
            notification_id: notifId,
            userId: payload.user_id,
            user_id: payload.user_id,
            type: payload.type,
            targetId: resolvedTargetId,
            target_id: resolvedTargetId,
            image_url: payload.image_url ?? "",
            channelId: payload.channel_id ?? getChannelId(payload.type),
          },
        },
        is_read: false,
        metadata: { source: "fcm_service" },
        created_at: now,
        updated_at: now,
      });
    }

    log(`Saved to database with id: ${notifId}`);
  } catch (e) {
    logError("saveNotificationToDatabase failed (non-fatal)", e);
  }
}

// ── Badge count ───────────────────────────────────────────────────
// deno-lint-ignore no-explicit-any
export async function getUnreadCountForUser(supabase: any, userId: string): Promise<number> {
  try {
    const [notifResult, chatResult] = await Promise.all([
      supabase
        .from("notifications")
        .select("*", { count: "exact", head: true })
        .eq("user_id", userId)
        .eq("is_read", false),
      supabase.rpc("get_total_unread_chat_count", { p_user_id: userId }),
    ]);

    const notifs = (notifResult.count as number) ?? 0;
    const chats = (chatResult.data as number) ?? 0;
    return notifs + chats;
  } catch (e) {
    logError("getUnreadCountForUser failed", e);
    return 1; // non-zero fallback so badge shows something
  }
}