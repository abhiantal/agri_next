// ============================================================
// SUPABASE EDGE FUNCTION: razorpay-webhook
// PURPOSE: Automated fail-safe webhook handler that provisions
//          subscriptions directly when Razorpay confirms payment,
//          handles failed payments, auto-debit renewals, and refunds.
// ============================================================

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createHmac, timingSafeEqual } from "node:crypto";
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

const EXPECTED_PRICES: Record<string, { monthly: number; annual?: number }> = {
  pass_24h: { monthly: 900 },
  pass_7d: { monthly: 1900 },
  pro: { monthly: 4900, annual: 39900 },
  ultimate: { monthly: 9900, annual: 79900 },
  creator_vip: { monthly: 19900, annual: 159900 },
  study_squad: { monthly: 29900, annual: 239900 },
  boost_basic_3d: { monthly: 2900 },
  boost_weekly_7d: { monthly: 5900 },
  boost_super_15d: { monthly: 9900 },
};

function resolvePlanType(canonicalPlanId: string): string {
  if (canonicalPlanId === "study_squad") return "study_squad";
  if (canonicalPlanId.startsWith("pass_")) return "pass";
  if (canonicalPlanId.startsWith("boost_")) return "boost";
  return "subscription";
}

function tierRank(tier: string | null | undefined): number {
  switch ((tier ?? "free").toLowerCase().trim()) {
    case "creator_vip":
    case "vip":
    case "elite":
      return 3;
    case "ultimate":
    case "squad":
      return 2;
    case "pro":
      return 1;
    default:
      return 0;
  }
}

async function constantTimeEqual(a: string, b: string): Promise<boolean> {
  const enc = new TextEncoder();
  const [da, db] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(a)),
    crypto.subtle.digest("SHA-256", enc.encode(b)),
  ]);
  return timingSafeEqual(new Uint8Array(da), new Uint8Array(db));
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

    // Verify webhook signature in constant time (HMAC-SHA256)
    const expectedSignature = createHmac("sha256", webhookSecret)
      .update(rawBody)
      .digest("hex");

    if (!(await constantTimeEqual(expectedSignature, signature))) {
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
      let order = event.payload?.order?.entity || {};
      const orderId = payment.order_id || order.id;

      // Authoritative order fetch when payment webhook omits order notes (never trust client SDK payment.notes override!)
      if (orderId && (!order.notes || !order.notes.plan_id)) {
        const keyId = Deno.env.get("RAZORPAY_KEY_ID");
        const keySecret = Deno.env.get("RAZORPAY_KEY_SECRET");
        if (keyId && keySecret) {
          try {
            const authHeaderRzp = "Basic " + btoa(`${keyId}:${keySecret}`);
            const rzpOrderResp = await fetch(`https://api.razorpay.com/v1/orders/${orderId}`, {
              headers: { Authorization: authHeaderRzp },
            });
            if (rzpOrderResp.ok) {
              order = await rzpOrderResp.json();
            }
          } catch (e) {
            console.error("Failed to fetch authoritative order for webhook:", e);
          }
        }
      }

      // Server order.notes strictly overrides any client payment.notes
      const notes = { ...(payment.notes || {}), ...(order.notes || {}) };
      const rawUserId = notes.user_id;
      const rawPlanId = notes.plan_id;
      const canonicalPlanId = normalizePlanId(rawPlanId || "");
      const billingCycle = notes.billing_cycle || "monthly";

      const userResolution = rawUserId ? await resolveCanonicalUser(supabase, rawUserId.toString()) : { userId: null };
      const userId = userResolution.userId || rawUserId;

      if (userId && canonicalPlanId && EXPECTED_PRICES[canonicalPlanId]) {
        const expectedConfig = EXPECTED_PRICES[canonicalPlanId];
        const expectedPaise = billingCycle === "annual" && expectedConfig.annual
          ? expectedConfig.annual
          : expectedConfig.monthly;
        const paidPaise = Number(payment.amount ?? order.amount ?? 0);

        if (paidPaise < expectedPaise) {
          console.error(`Webhook price mismatch for order ${orderId}: paid=${paidPaise} < expected=${expectedPaise}`);
          return new Response("Payment amount mismatch", { status: 400 });
        }

        const isSquad = canonicalPlanId === "study_squad";
        const planType = resolvePlanType(canonicalPlanId);
        const startedAt = new Date().toISOString();
        const durationDays = billingCycle === "annual"
          ? 365
          : (canonicalPlanId === "pass_24h" ? 1 : (canonicalPlanId === "pass_7d" ? 7 : 30));
        const newExpiryMs = Date.now() + durationDays * 24 * 60 * 60 * 1000;
        const expiresAt = new Date(newExpiryMs).toISOString();

        const txOrderKey = orderId || payment.id;
        const [{ data: userProfile }, { data: existingTx }] = await Promise.all([
          supabase
            .from("user_profiles")
            .select("username, display_name, profile_url, subscription_tier, subscription_status, subscription_expires_at, badge_type")
            .eq("user_id", userId)
            .maybeSingle(),
          supabase
            .from("payment_transactions")
            .select("id, status, metadata, squad_members")
            .eq("razorpay_order_id", txOrderKey)
            .maybeSingle(),
        ]);

        const ownName = userProfile?.display_name || userProfile?.username || "Time Chart User";

        // Preserve existing invite_code & squad_members instead of overwriting them!
        let squadInviteCode: string | null = existingTx?.metadata?.invite_code || null;
        let squadMembers: any[] = Array.isArray(existingTx?.squad_members) ? existingTx.squad_members : [];

        if (isSquad) {
          if (!squadInviteCode) {
            const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
            const rnd = new Uint32Array(6);
            crypto.getRandomValues(rnd);
            let code = "";
            for (let i = 0; i < 4; i++) {
              code += chars.charAt(rnd[i] % chars.length);
            }
            code += (10 + (rnd[4] % 90)).toString();
            squadInviteCode = code;
          }
          if (squadMembers.length === 0) {
            squadMembers = [
              {
                user_id: userId,
                name: userProfile?.display_name || "Squad Host",
                username: userProfile?.username || "user",
                avatar_url: userProfile?.profile_url || null,
                is_owner: true,
                role: "owner",
                joined_at: startedAt,
                slot_index: 0,
              },
            ];
          }
        }

        const mergedMetadata: Record<string, any> = {
          ...(existingTx?.metadata && typeof existingTx.metadata === "object" ? existingTx.metadata : {}),
          webhook_event: eventType,
          canonical_plan_id: canonicalPlanId,
          started_at: existingTx?.metadata?.started_at || startedAt,
          expires_at: existingTx?.metadata?.expires_at || expiresAt,
        };
        if (squadInviteCode) {
          mergedMetadata.invite_code = squadInviteCode;
        }

        await supabase.from("payment_transactions").upsert({
          user_id: userId,
          own_name: ownName,
          plan_id: canonicalPlanId,
          plan_type: planType,
          billing_cycle: billingCycle,
          amount_inr: paidPaise / 100,
          currency: payment.currency || "INR",
          razorpay_order_id: txOrderKey,
          razorpay_payment_id: payment.id,
          razorpay_signature: signature,
          status: "success",
          metadata: mergedMetadata,
          squad_members: isSquad ? squadMembers : (existingTx?.squad_members ?? []),
          updated_at: startedAt,
        }, { onConflict: "razorpay_order_id" });

        // Skip re-extending profile if order was already provisioned by verify-razorpay-payment
        if (existingTx?.status === "success") {
          console.log(`Order ${txOrderKey} already active; metadata reconciled safely.`);
          return new Response(JSON.stringify({ status: "ok", reconciled: true }), {
            status: 200,
            headers: { "Content-Type": "application/json" },
          });
        }

        // Determine tier & duration
        let targetTier = "";
        let badgeType: string | null = null;

        switch (canonicalPlanId) {
          case "pass_24h":
          case "pass_7d":
          case "pro":
            targetTier = "pro";
            badgeType = "bronze";
            break;
          case "ultimate":
          case "study_squad":
            targetTier = "ultimate";
            badgeType = "gold_crown";
            break;
          case "creator_vip":
            targetTier = "creator_vip";
            badgeType = "verified_check";
            break;
          default:
            targetTier = "";
        }

        if (targetTier !== "") {
          let appliedTier = targetTier;
          let appliedBadge = badgeType;
          let appliedExpiresAt = expiresAt;

          const existingActive =
            userProfile &&
            (userProfile.subscription_status === "active" || userProfile.subscription_status === "lifetime") &&
            (!userProfile.subscription_expires_at ||
              new Date(userProfile.subscription_expires_at).getTime() > Date.now());

          if (existingActive && userProfile) {
            const existingRank = tierRank(userProfile.subscription_tier);
            const targetRank = tierRank(targetTier);
            const existingExpMs = userProfile.subscription_expires_at
              ? new Date(userProfile.subscription_expires_at).getTime()
              : null;

            if (existingRank > targetRank) {
              appliedTier = userProfile.subscription_tier;
              appliedBadge = userProfile.badge_type || badgeType;
              appliedExpiresAt = existingExpMs === null
                ? expiresAt
                : new Date(Math.max(existingExpMs, newExpiryMs)).toISOString();
            } else if (existingRank === targetRank && existingExpMs !== null) {
              appliedExpiresAt = new Date(Math.max(existingExpMs, newExpiryMs)).toISOString();
            }
          }

          await supabase
            .from("user_profiles")
            .update({
              subscription_tier: appliedTier,
              subscription_expires_at: appliedExpiresAt,
              subscription_status: "active",
              badge_type: appliedBadge,
              updated_at: new Date().toISOString(),
            })
            .eq("user_id", userId);

          console.log(`✅ Webhook provisioned ${appliedTier} for user: ${userId}`);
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
      const orderKey = payment.order_id || payment.id;

      const userResolution = rawUserId ? await resolveCanonicalUser(supabase, rawUserId.toString()) : { userId: null };
      const userId = userResolution.userId || rawUserId;

      if (userId && planId && orderKey) {
        const [{ data: existingTx }, { data: userProfile }] = await Promise.all([
          supabase
            .from("payment_transactions")
            .select("status")
            .eq("razorpay_order_id", orderKey)
            .maybeSingle(),
          supabase
            .from("user_profiles")
            .select("username, display_name")
            .eq("user_id", userId)
            .maybeSingle(),
        ]);

        if (existingTx?.status === "success") {
          console.log(`Ignoring payment.failed for already successful order: ${orderKey}`);
        } else {
          const ownName = userProfile?.display_name || userProfile?.username || "Time Chart User";
          await supabase.from("payment_transactions").upsert({
            user_id: userId,
            own_name: ownName,
            plan_id: planId,
            plan_type: resolvePlanType(planId),
            billing_cycle: notes.billing_cycle || "monthly",
            amount_inr: (payment.amount || 0) / 100,
            currency: payment.currency || "INR",
            razorpay_order_id: orderKey,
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
    }

    // ============================================================
    // 3. REFUNDS (refund.processed, payment.refunded)
    // ============================================================
    else if (eventType === "refund.processed" || eventType === "payment.refunded") {
      const payment = event.payload?.payment?.entity || {};
      const refund = event.payload?.refund?.entity || {};
      const orderId = payment.order_id || refund.order_id || null;
      const paymentId = payment.id || refund.payment_id || null;

      let existingTx: any = null;
      if (orderId) {
        const { data } = await supabase
          .from("payment_transactions")
          .select("id, user_id, plan_id, plan_type, metadata")
          .eq("razorpay_order_id", orderId)
          .maybeSingle();
        existingTx = data;
      }
      if (!existingTx && paymentId) {
        const { data } = await supabase
          .from("payment_transactions")
          .select("id, user_id, plan_id, plan_type, metadata")
          .eq("razorpay_payment_id", paymentId)
          .maybeSingle();
        existingTx = data;
      }

      if (existingTx) {
        await supabase
          .from("payment_transactions")
          .update({
            status: "refunded",
            metadata: {
              ...(existingTx.metadata && typeof existingTx.metadata === "object" ? existingTx.metadata : {}),
              refund_id: refund.id,
              refund_amount: (refund.amount || 0) / 100,
              refunded_at: new Date().toISOString(),
            },
            updated_at: new Date().toISOString(),
          })
          .eq("id", existingTx.id);

        if (existingTx.plan_type !== "boost") {
          await supabase
            .from("user_profiles")
            .update({
              subscription_tier: "free",
              subscription_status: "refunded",
              subscription_expires_at: null,
              badge_type: "none",
              updated_at: new Date().toISOString(),
            })
            .eq("user_id", existingTx.user_id);

          console.log(`🔄 Processed refund & revoked tier for user: ${existingTx.user_id}`);
        } else {
          console.log(`🔄 Processed boost refund (kept subscription intact) for user: ${existingTx.user_id}`);
        }
      }
    }

    // ============================================================
    // 4. SUBSCRIPTION STATUS CHANGES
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
      const rawSubUser = notes.user_id;
      const subUserRes = rawSubUser ? await resolveCanonicalUser(supabase, rawSubUser.toString()) : { userId: null };
      const userId = subUserRes.userId || rawSubUser;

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
          updatePayload.badge_type = "none";
          updatePayload.subscription_expires_at = null;
        }

        await supabase
          .from("user_profiles")
          .update(updatePayload)
          .eq("user_id", userId);
        console.log(`ℹ️ Marked subscription ${status} (${eventType}) for user: ${userId}`);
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
