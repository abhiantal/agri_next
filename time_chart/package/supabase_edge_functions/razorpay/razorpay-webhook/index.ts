// ============================================================
// SUPABASE EDGE FUNCTION: razorpay-webhook
// PURPOSE: Automated fail-safe webhook handler that provisions
//          subscriptions directly when Razorpay confirms payment,
//          handles failed payments, auto-debit renewals, and refunds.
// ============================================================

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createHmac } from "node:crypto";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.0";

// Canonical Plan ID Normalizer
function normalizePlanId(id: string): string {
  switch (id) {
    case "crunch_pass": return "pass_24h";
    case "sprint_pass": return "pass_7d";
    case "pro_achiever": return "pro";
    case "ultimate_elite": return "ultimate";
    case "vip": return "creator_vip";
    case "squad": return "study_squad";
    default: return id;
  }
}

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

async function resolveCanonicalUser(
  supabase: any,
  identifier: string
): Promise<{ userId: string | null; email?: string }> {
  const trimmed = identifier.trim();
  if (UUID_REGEX.test(trimmed)) {
    return { userId: trimmed };
  }

  // 1. Search in user_profiles by username or email
  try {
    const { data: byUsername } = await supabase
      .from("user_profiles")
      .select("user_id, email, username")
      .ilike("username", trimmed)
      .limit(1)
      .maybeSingle();

    if (byUsername?.user_id) {
      return { userId: byUsername.user_id, email: byUsername.email };
    }

    const { data: byEmail } = await supabase
      .from("user_profiles")
      .select("user_id, email, username")
      .ilike("email", trimmed)
      .limit(1)
      .maybeSingle();

    if (byEmail?.user_id) {
      return { userId: byEmail.user_id, email: byEmail.email };
    }
  } catch (e) {
    console.error("user_profiles lookup error:", e);
  }

  try {
    const { data: usersData } = await supabase.auth.admin.listUsers();
    const match = usersData?.users?.find(
      (u: any) => u.email?.toLowerCase() === trimmed.toLowerCase()
    );
    if (match?.id) {
      return { userId: match.id, email: match.email };
    }
  } catch (e) {
    console.error("auth.admin lookup error:", e);
  }

  return { userId: null };
}

serve(async (req) => {
  try {
    const rawBody = await req.text();
    const signature = req.headers.get("x-razorpay-signature");

    const webhookSecret = Deno.env.get("RAZORPAY_WEBHOOK_SECRET");
    if (!webhookSecret) {
      console.error("RAZORPAY_WEBHOOK_SECRET not configured");
      return new Response("Webhook secret not configured", { status: 500 });
    }

    if (!signature) {
      return new Response("Missing signature header", { status: 400 });
    }

    // Verify webhook signature (HMAC-SHA256)
    const expectedSignature = createHmac("sha256", webhookSecret)
      .update(rawBody)
      .digest("hex");

    if (expectedSignature !== signature) {
      console.error("Webhook signature mismatch!");
      return new Response("Invalid signature", { status: 400 });
    }

    const event = JSON.parse(rawBody);
    const eventType = event.event;

    console.log(`Processing Razorpay Webhook event: ${eventType}`);

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    // ============================================================
    // 1. PAYMENT SUCCESS & RENEWAL (order.paid, payment.captured, subscription.charged, subscription.activated)
    // ============================================================
    if (
      eventType === "payment.captured" ||
      eventType === "order.paid" ||
      eventType === "subscription.charged" ||
      eventType === "subscription.activated"
    ) {
      const payment = event.payload?.payment?.entity || event.payload?.subscription?.entity || {};
      const order = event.payload?.order?.entity || {};
      const notes = { ...(order.notes || {}), ...(payment.notes || {}) };
      const rawUserId = notes.user_id;
      const rawPlanId = notes.plan_id;
      const canonicalPlanId = normalizePlanId(rawPlanId || "");
      const billingCycle = notes.billing_cycle || "monthly";

      const userResolution = rawUserId ? await resolveCanonicalUser(supabase, rawUserId.toString()) : { userId: null };
      const userId = userResolution.userId || rawUserId;

      if (userId && canonicalPlanId) {
        const isSquad = canonicalPlanId === "study_squad";
        const planType = isSquad ? "study_squad" : "subscription";
        const startedAt = new Date().toISOString();
        const durationDays = billingCycle === "annual" ? 365 : (canonicalPlanId === "pass_24h" ? 1 : (canonicalPlanId === "pass_7d" ? 7 : 30));
        const expiresAt = new Date(Date.now() + durationDays * 24 * 60 * 60 * 1000).toISOString();

        const { data: userProfile } = await supabase
          .from("user_profiles")
          .select("username, display_name, profile_url")
          .eq("user_id", userId)
          .maybeSingle();

        const ownName = userProfile?.display_name || userProfile?.username || "Time Chart User";

        // Record or update transaction in payment_transactions
        await supabase.from("payment_transactions").upsert({
          user_id: userId,
          own_name: ownName,
          plan_id: canonicalPlanId,
          plan_type: planType,
          billing_cycle: billingCycle,
          amount_inr: (payment.amount || 0) / 100,
          currency: payment.currency || "INR",
          razorpay_order_id: payment.order_id || payment.id,
          razorpay_payment_id: payment.id,
          razorpay_signature: signature,
          status: "success",
          metadata: {
            webhook_event: eventType,
            payload: event.payload,
            started_at: startedAt,
            expires_at: expiresAt,
          },
          updated_at: startedAt,
        }, { onConflict: "razorpay_order_id" });

        // Determine tier & duration
        let targetTier = "free";
        let daysToAdd = 30;
        let badgeType: string | null = null;

        switch (canonicalPlanId) {
          case "pass_24h":
            targetTier = "pro";
            daysToAdd = 1;
            badgeType = "bronze";
            break;
          case "pass_7d":
            targetTier = "pro";
            daysToAdd = 7;
            badgeType = "bronze";
            break;
          case "pro":
            targetTier = "pro";
            daysToAdd = billingCycle === "annual" ? 365 : 30;
            badgeType = "bronze";
            break;
          case "ultimate":
          case "study_squad":
            targetTier = "ultimate";
            daysToAdd = billingCycle === "annual" ? 365 : 30;
            badgeType = "gold_crown";
            break;
          case "creator_vip":
            targetTier = "creator_vip";
            daysToAdd = billingCycle === "annual" ? 365 : 30;
            badgeType = "verified_check";
            break;
          default:
            targetTier = "";
        }

        if (targetTier !== "") {
          const expiresAt = new Date(Date.now() + daysToAdd * 24 * 60 * 60 * 1000).toISOString();

          await supabase
            .from("user_profiles")
            .update({
              subscription_tier: targetTier,
              subscription_expires_at: expiresAt,
              subscription_status: "active",
              badge_type: badgeType,
              updated_at: new Date().toISOString(),
            })
            .eq("user_id", userId);

          console.log(`✅ Provisioned ${targetTier} for user: ${userId}`);
        }
      }
    }

    // ============================================================
    // 2. PAYMENT FAILED (payment.failed)
    // ============================================================
    else if (eventType === "payment.failed") {
      const payment = event.payload?.payment?.entity || {};
      const notes = payment.notes || {};
      const rawUserId = notes.user_id;
      const planId = normalizePlanId(notes.plan_id || "pro");

      const userResolution = rawUserId ? await resolveCanonicalUser(supabase, rawUserId.toString()) : { userId: null };
      const userId = userResolution.userId || rawUserId;

      if (userId && planId) {
        const { data: userProfile } = await supabase
          .from("user_profiles")
          .select("username, display_name")
          .eq("user_id", userId)
          .maybeSingle();

        const ownName = userProfile?.display_name || userProfile?.username || "Time Chart User";

        await supabase.from("payment_transactions").upsert({
          user_id: userId,
          own_name: ownName,
          plan_id: planId,
          billing_cycle: notes.billing_cycle || "monthly",
          amount_inr: (payment.amount || 0) / 100,
          currency: payment.currency || "INR",
          razorpay_order_id: payment.order_id || payment.id,
          razorpay_payment_id: payment.id,
          razorpay_signature: signature,
          status: "failed",
          metadata: {
            webhook_event: eventType,
            error_code: payment.error_code,
            error_description: payment.error_description,
          },
          updated_at: new Date().toISOString(),
        }, { onConflict: "razorpay_order_id" });
        console.log(`⚠️ Logged failed payment for user: ${userId}`);
      }
    }

    // ============================================================
    // 3. REFUNDS (refund.processed, payment.refunded)
    // ============================================================
    else if (eventType === "refund.processed" || eventType === "payment.refunded") {
      const payment = event.payload?.payment?.entity || {};
      const refund = event.payload?.refund?.entity || {};
      const orderId = payment.order_id || refund.payment_id;

      if (orderId) {
        const { data: existingTx } = await supabase
          .from("payment_transactions")
          .select("user_id, plan_id")
          .eq("razorpay_order_id", orderId)
          .maybeSingle();

        if (existingTx) {
          await supabase
            .from("payment_transactions")
            .update({
              status: "refunded",
              metadata: {
                refund_id: refund.id,
                refund_amount: (refund.amount || 0) / 100,
                refunded_at: new Date().toISOString(),
              },
              updated_at: new Date().toISOString(),
            })
            .eq("razorpay_order_id", orderId);

          await supabase
            .from("user_profiles")
            .update({
              subscription_tier: "free",
              subscription_status: "refunded",
              badge_type: "none",
              updated_at: new Date().toISOString(),
            })
            .eq("user_id", existingTx.user_id);

          console.log(`🔄 Processed refund & revoked tier for user: ${existingTx.user_id}`);
        }
      }
    }

    // ============================================================
    // 3. SUBSCRIPTION STATUS CHANGES
    // ============================================================
    else if (
      eventType === "subscription.cancelled" ||
      eventType === "subscription.halted" ||
      eventType === "subscription.paused" ||
      eventType === "subscription.resumed" ||
      eventType === "subscription.completed"
    ) {
      const sub = event.payload?.subscription?.entity || {};
      const notes = sub.notes || {};
      const userId = notes.user_id;

      if (userId) {
        let status = "active";
        let tier: string | null = null;
        if (eventType === "subscription.cancelled") status = "cancelled";
        else if (eventType === "subscription.halted") status = "halted";
        else if (eventType === "subscription.paused") status = "paused";
        else if (eventType === "subscription.completed") {
          status = "completed";
          tier = "free";
        }

        const updatePayload: Record<string, any> = {
          subscription_status: status,
          updated_at: new Date().toISOString(),
        };
        if (tier !== null) {
          updatePayload.subscription_tier = tier;
        }

        await supabase
          .from("user_profiles")
          .update(updatePayload)
          .eq("user_id", userId);
        console.log(`ℹ️ Marked subscription ${status} (${eventType}) for user: ${userId}`);
      }
    }

    // ============================================================
    // 4. REFUND PROCESSED (Immediately Revoke Tier to Free)
    // ============================================================
    else if (eventType === "refund.processed") {
      const refund = event.payload?.refund?.entity || {};
      const paymentId = refund.payment_id;

      if (paymentId) {
        const { data: tx } = await supabase
          .from("payment_transactions")
          .update({
            status: "refunded",
            metadata: { refund: refund },
            updated_at: new Date().toISOString(),
          })
          .eq("razorpay_payment_id", paymentId)
          .select("user_id")
          .maybeSingle();

        if (tx?.user_id) {
          await supabase
            .from("user_profiles")
            .update({
              subscription_tier: "free",
              subscription_status: "refunded",
              updated_at: new Date().toISOString(),
            })
            .eq("user_id", tx.user_id);
          console.log(`🔒 Revoked tier to free on refund for user: ${tx.user_id}`);
        }
        console.log(`ℹ️ Marked transaction refunded for payment: ${paymentId}`);
      }
    }

    return new Response(JSON.stringify({ status: "ok" }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  } catch (error: any) {
    console.error("Webhook processing error:", error);
    return new Response(JSON.stringify({ error: error.message }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }
});
