// supabase/functions/notifications/task-scheduler/index.ts
// Runs every 1 minute to sweep time-based notification engines and process pending queue items.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  sendBatchNotifications,
  saveNotificationToDatabase,
  getUnreadCountForUser,
  getChannelId,
  isAuthorizedServiceRole,
  NotificationPayload,
  log,
  logError,
} from "../_shared/fcm.ts";
import { formatTitle, formatBody, cleanBody } from "../_shared/notification_copy.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

interface SendPayload {
  type: string;
  title: string;
  body: string;
  data?: Record<string, string>;
  priority?: "high" | "normal";
}

Deno.serve(async (req: Request) => {
  if (!(await isAuthorizedServiceRole(req))) {
    return new Response(
      JSON.stringify({ success: false, error: "Forbidden: service_role authorization required" }),
      { status: 403, headers: { "Content-Type": "application/json" } }
    );
  }

  const start = Date.now();
  log("========== task-scheduler ==========");

  try {
    // 1. Run the master orchestrator sweep across all engines
    const { data: engineResults, error: engineError } =
      await supabase.rpc("fn_run_notification_engines");
    if (engineError) logError("Engine failure", engineError);
    else log("Engine results", engineResults);

    // 2. Process pending rows in notification_queue
    const queue = await processNotificationQueue();

    const results = {
      engines: engineResults ?? null,
      engine_error: engineError ? (engineError as Error).message : null,
      queue,
      execution_ms: Date.now() - start,
    };

    log("Complete", results);
    return new Response(
      JSON.stringify({ success: true, timestamp: new Date().toISOString(), results }),
      { headers: { "Content-Type": "application/json" } }
    );
  } catch (e) {
    logError("FATAL in task-scheduler", e);
    return new Response(
      JSON.stringify({ success: false, error: (e as Error).message }),
      { status: 500, headers: { "Content-Type": "application/json" } }
    );
  }
});

async function processNotificationQueue() {
  const counts = { processed: 0, failed: 0, expired: 0 };
  const nowIso = new Date().toISOString();

  // 1. Mark expired rows before draining
  try {
    await supabase
      .from("notification_queue")
      .update({
        status: "expired",
        processed_at: nowIso,
        error_message: "TTL expired before cron queue sweep",
      })
      .eq("status", "pending")
      .not("expires_at", "is", null)
      .lt("expires_at", nowIso);
  } catch (e) {
    logError("Error in queue expiration check", e);
  }

  // 2. Fetch pending rows
  const { data: queue, error } = await supabase
    .from("notification_queue")
    .select("*")
    .eq("status", "pending")
    .order("created_at", { ascending: true })
    .limit(100);

  if (error) throw error;
  if (!queue?.length) return counts;

  log(`Processing ${queue.length} queued notifications`);

  for (const item of queue) {
    try {
      if (item.expires_at && new Date(item.expires_at).getTime() < Date.now()) {
        await supabase.from("notification_queue").update({
          status: "expired",
          processed_at: new Date().toISOString(),
          error_message: "TTL expired at drain time",
        }).eq("id", item.id);
        counts.expired++;
        continue;
      }

      const notifType = item.type || "system";
      const rawTitle = (item.title || "").trim();
      const rawBody = (item.body || "").trim();

      const resolvedTitle = formatTitle(notifType, rawTitle, (item.data as Record<string, unknown>) ?? {});
      const cleanedBody = cleanBody(rawBody);
      const resolvedBody = cleanedBody.length > 0 ? cleanedBody : formatBody(notifType, item.data ?? {});

      await notify(
        item.user_id,
        {
          type: notifType,
          title: resolvedTitle,
          body: resolvedBody,
          data: item.data ?? {},
          priority: "high",
        },
        item.id
      );

      await supabase.from("notification_queue").update({
        status: "processed",
        processed_at: new Date().toISOString(),
      }).eq("id", item.id);
      counts.processed++;
    } catch (e) {
      logError(`Queue item ${item.id} failed`, e);
      await supabase
        .from("notification_queue")
        .update({
          status: "failed",
          error_message: (e as Error).message,
          processed_at: new Date().toISOString(),
        })
        .eq("id", item.id);
      counts.failed++;
    }
  }

  return counts;
}

async function notify(
  userId: string,
  payload: SendPayload,
  queueId?: string
): Promise<{ success: boolean; error?: string }> {
  try {
    const { data: tokens } = await supabase
      .from("fcm_tokens")
      .select("id, token, platform")
      .eq("user_id", userId)
      .eq("is_active", true);

    const badge_count = await getUnreadCountForUser(supabase, userId);

    const image_url = payload.data?.sender_avatar
      ?? payload.data?.avatar_url
      ?? payload.data?.image
      ?? payload.data?.photo_url
      ?? undefined;

    const resolvedTargetId =
      (payload.data?.target_id as string)
      ?? (payload.data?.targetId as string)
      ?? (payload.data?.task_id as string)
      ?? (payload.data?.taskId as string)
      ?? (payload.data?.bucket_id as string)
      ?? (payload.data?.goal_id as string)
      ?? (payload.data?.diary_id as string)
      ?? undefined;

    const notifId = queueId ?? crypto.randomUUID();

    const notifPayload: NotificationPayload = {
      id: notifId,
      user_id: userId,
      type: payload.type,
      title: payload.title,
      body: payload.body,
      data: payload.data ?? {},
      target_id: resolvedTargetId,
      channel_id: getChannelId(payload.type),
      image_url,
      badge_count,
      icon: (payload.data?.icon as string) ?? "ic_notification",
    };

    if (!tokens?.length) {
      await saveNotificationToDatabase(supabase, notifPayload, 0, 0);
      return { success: false, error: "NO_TOKENS" };
    }

    const { sent, failed } =
      await sendBatchNotifications(tokens, notifPayload, supabase);
    await saveNotificationToDatabase(supabase, notifPayload, sent, failed);
    return { success: sent > 0 };
  } catch (e) {
    logError(`notify() failed for user=${userId}`, e);
    return { success: false, error: (e as Error).message };
  }
}
