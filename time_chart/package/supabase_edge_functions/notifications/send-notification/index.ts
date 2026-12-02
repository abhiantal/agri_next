// supabase/functions/notifications/send-notification/index.ts
// Sends a push notification to a specific user via FCM v1 API and saves to database.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  sendBatchNotifications,
  saveNotificationToDatabase,
  getUnreadCountForUser,
  isAuthorizedServiceRole,
  NotificationPayload,
  log,
  logError,
} from "../_shared/fcm.ts";
import { formatTitle, formatBody, cleanBody } from "../_shared/notification_copy.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  if (!(await isAuthorizedServiceRole(req))) {
    return json({ error: "Forbidden: service_role authorization required" }, 403);
  }

  log("========== send-notification invoked ==========");

  try {
    let body: Record<string, unknown>;
    try {
      body = (await req.json()) as Record<string, unknown>;
    } catch {
      return json({ error: "Invalid JSON body" }, 400);
    }

    if (body.diagnostic === true) {
      return json({
        status: "alive",
        timestamp: new Date().toISOString(),
        env: {
          has_supabase_url: !!Deno.env.get("SUPABASE_URL"),
          has_service_role: !!Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
          has_fcm_key: !!Deno.env.get("FCM_SERVICE_ACCOUNT_KEY"),
        },
      });
    }

    const {
      user_id,
      type,
      title,
      body: bodyText,
      data,
      target_id,
      image_url,
      channel_id,
      queue_id,
      id,
      expires_at,
      icon,
    } = body as {
      user_id?: string;
      type?: string;
      title?: string;
      body?: string;
      data?: Record<string, string>;
      target_id?: string;
      image_url?: string;
      channel_id?: string;
      queue_id?: string;
      id?: string;
      expires_at?: string;
      icon?: string;
    };

    if (!user_id) return json({ error: "user_id is required" }, 400);

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
    );

    // TTL Check: Do not push expired notifications
    if (expires_at && new Date(expires_at).getTime() < Date.now()) {
      log(`Notification expired at ${expires_at}, discarding push`);
      if (queue_id) {
        await supabase
          .from("notification_queue")
          .update({
            status: "expired",
            processed_at: new Date().toISOString(),
            error_message: "TTL expired before send",
          })
          .eq("id", queue_id);
      }
      return json({ success: false, reason: "EXPIRED" });
    }

    const { data: tokens, error: tokenErr } = await supabase
      .from("fcm_tokens")
      .select("id, token, platform")
      .eq("user_id", user_id)
      .eq("is_active", true);

    if (tokenErr) {
      logError("Failed to fetch tokens", tokenErr);
      return json({ error: "Failed to fetch FCM tokens" }, 500);
    }

    const badge_count = await getUnreadCountForUser(supabase, user_id);

    const notifType = (type as string) ?? "system";
    const rawTitle = (title as string) || "";
    const rawBody = (bodyText as string) || "";

    const finalTitle = formatTitle(notifType, rawTitle, (data as Record<string, unknown>) || {});
    const cleanedRawBody = cleanBody(rawBody);
    const finalBody = cleanedRawBody.length > 0 ? cleanedRawBody : formatBody(notifType, data || {});

    const resolvedImageUrl =
      image_url ??
      data?.sender_avatar ??
      data?.avatar_url ??
      data?.image ??
      data?.photo_url ??
      undefined;

    const resolvedTargetId =
      target_id ??
      (data?.target_id as string) ??
      (data?.targetId as string) ??
      (data?.task_id as string) ??
      (data?.taskId as string) ??
      (data?.bucket_id as string) ??
      (data?.goal_id as string) ??
      (data?.diary_id as string) ??
      undefined;

    const notifId = id ?? queue_id ?? crypto.randomUUID();

    const resolvedIcon =
      icon ??
      (data?.icon as string) ??
      "ic_notification";

    const notifPayload: NotificationPayload = {
      id: notifId,
      user_id,
      type: (type as string) ?? "system",
      title: finalTitle,
      body: finalBody,
      data,
      target_id: resolvedTargetId,
      image_url: resolvedImageUrl,
      channel_id,
      badge_count,
      icon: resolvedIcon,
    };

    // Deduplicate tokens
    const uniqueTokens: typeof tokens = [];
    const seenTokenStrings = new Set<string>();
    for (const t of tokens ?? []) {
      if (t.token && !seenTokenStrings.has(t.token)) {
        seenTokenStrings.add(t.token);
        uniqueTokens.push(t);
      }
    }

    if (!uniqueTokens || uniqueTokens.length === 0) {
      log("No FCM tokens found — saving to inbox only");
      await saveNotificationToDatabase(supabase, notifPayload, 0, 0);
      if (queue_id) await markQueueProcessed(supabase, queue_id);
      return json({ success: true, sent: 0, failed: 0, message: "No tokens, saved to inbox" });
    }

    const { sent, failed, results } = await sendBatchNotifications(uniqueTokens, notifPayload, supabase);
    await saveNotificationToDatabase(supabase, notifPayload, sent, failed);

    if (queue_id) await markQueueProcessed(supabase, queue_id);

    log(`Complete — sent=${sent} failed=${failed}`);
    return json({ success: sent > 0, sent, failed, results });
  } catch (e) {
    logError("CRITICAL ERROR in send-notification", e);
    return json({ error: (e as Error).message }, 500);
  }
});

// deno-lint-ignore no-explicit-any
async function markQueueProcessed(supabase: any, queueId: string): Promise<void> {
  try {
    await supabase
      .from("notification_queue")
      .update({ status: "processed", processed_at: new Date().toISOString() })
      .eq("id", queueId);
  } catch (e) {
    logError("markQueueProcessed failed", e);
  }
}

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
