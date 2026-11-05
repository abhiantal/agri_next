// ============================================================
// SUPABASE EDGE FUNCTION: verify-razorpay-payment
// PURPOSE: Zero-Trust cryptographic HMAC-SHA256 signature verification,
//          server-side Razorpay order & payment reconciliation,
//          tamper prevention, and service_role entitlement provisioning.
// ============================================================

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createHmac } from "node:crypto";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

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

// Strict Server Catalog Pricing in Paise (INR * 100)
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
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const body = await req.json();
    const {
      razorpay_order_id,
      razorpay_payment_id,
      razorpay_signature,
      user_id: clientUserId,
    } = body;

    if (!razorpay_order_id || !razorpay_payment_id || !razorpay_signature) {
      return new Response(
        JSON.stringify({ verified: false, error: "Missing required verification parameters" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const keyId = Deno.env.get("RAZORPAY_KEY_ID");
    const keySecret = Deno.env.get("RAZORPAY_KEY_SECRET");

    if (!keySecret || !keyId) {
      throw new Error("Razorpay credentials not configured in Supabase environment secrets");
    }

    // 1. Cryptographic HMAC-SHA256 signature verification
    const expectedSignature = createHmac("sha256", keySecret)
      .update(`${razorpay_order_id}|${razorpay_payment_id}`)
      .digest("hex");

    if (expectedSignature !== razorpay_signature) {
      console.error(`Signature mismatch for order: ${razorpay_order_id}`);
      return new Response(
        JSON.stringify({ verified: false, error: "Cryptographic signature mismatch! Payment tampering detected." }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // 2. ZERO-TRUST: Fetch Order details directly from Razorpay API
    // Never trust client-supplied plan_id, user_id, or billing_cycle!
    const authHeader = "Basic " + btoa(`${keyId}:${keySecret}`);
    const rzpOrderResponse = await fetch(`https://api.razorpay.com/v1/orders/${razorpay_order_id}`, {
      headers: { Authorization: authHeader },
    });

    if (!rzpOrderResponse.ok) {
      const errData = await rzpOrderResponse.text();
      console.error("Razorpay order fetch failed:", errData);
      return new Response(
        JSON.stringify({ verified: false, error: "Unable to verify order with payment gateway." }),
        { status: 502, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const orderData = await rzpOrderResponse.json();
    const notes = orderData.notes || {};
    const rawOrderUserId = notes.user_id;
    const accountIdentifier = notes.account_identifier;
    const rawPlanId = notes.plan_id;
    const billingCycle = notes.billing_cycle || "monthly";

    if (!rawOrderUserId || !rawPlanId) {
      return new Response(
        JSON.stringify({ verified: false, error: "Order metadata missing required plan or user assignment." }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Setup Supabase admin client
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!supabaseUrl || !serviceRoleKey) {
      throw new Error("Supabase credentials not configured in edge function environment");
    }
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    // Resolve order user to canonical UUID
    const orderUserResolution = await resolveCanonicalUser(supabase, rawOrderUserId.toString());
    const canonicalOrderUserId = orderUserResolution.userId || rawOrderUserId;

    // Validate clientUserId against order notes if provided
    if (clientUserId) {
      const clientTrimmed = clientUserId.toString().trim().toLowerCase();
      const matchesUuid = clientTrimmed === canonicalOrderUserId.toLowerCase();
      const matchesRaw = clientTrimmed === rawOrderUserId.toLowerCase();
      const matchesAccount = accountIdentifier && clientTrimmed === accountIdentifier.toLowerCase();

      if (!matchesUuid && !matchesRaw && !matchesAccount) {
        console.error(`User ID mismatch: client sent ${clientUserId}, order has ${rawOrderUserId}`);
        return new Response(
          JSON.stringify({ verified: false, error: "Unauthorized: User ID mismatch." }),
          { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
    }

    const orderUserId = canonicalOrderUserId;

    const canonicalPlanId = normalizePlanId(rawPlanId);

    // 3. Verify amount paid matches official catalog
    const planConfig = EXPECTED_PRICES[canonicalPlanId];
    if (planConfig) {
      const expectedAmount = billingCycle === "annual" && planConfig.annual ? planConfig.annual : planConfig.monthly;
      if (orderData.amount < expectedAmount) {
        console.error(`Price tampering detected: order amount ${orderData.amount} < expected ${expectedAmount}`);
        return new Response(
          JSON.stringify({ verified: false, error: "Payment amount does not match plan catalog." }),
          { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
    }

    // 4. Provision Entitlements via Supabase service_role

    // Resolve tier & duration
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
        // Boost packages do not change core membership tier
        targetTier = "";
    }

    // ANTI-REPLAY / DOUBLE-SPEND DEFENSE:
    // Check if this razorpay_order_id was already processed as success
    const { data: existingTx } = await supabase
      .from("payment_transactions")
      .select("id, status, metadata, user_id")
      .eq("razorpay_order_id", razorpay_order_id)
      .maybeSingle();

    if (existingTx && existingTx.status === "success") {
      console.log(`Order ${razorpay_order_id} was already processed. Rejecting replay extension.`);
      return new Response(
        JSON.stringify({
          verified: true,
          replayed: true,
          order_id: razorpay_order_id,
          payment_id: razorpay_payment_id,
          tier: targetTier,
          expires_at: existingTx.metadata?.expires_at,
          message: "Payment already verified and active.",
        }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const startedAt = new Date().toISOString();
    const expiresAt = new Date(Date.now() + daysToAdd * 24 * 60 * 60 * 1000).toISOString();
    const isSquad = canonicalPlanId === "study_squad";
    const planType = isSquad ? "study_squad" : "subscription";
    const amountINR = (orderData.amount || 0) / 100;

    // A. Update user_profiles if tier plan
    if (targetTier !== "") {
      const { error: profileError } = await supabase
        .from("user_profiles")
        .update({
          subscription_tier: targetTier,
          subscription_expires_at: expiresAt,
          subscription_status: "active",
          badge_type: badgeType,
          updated_at: startedAt,
        })
        .eq("user_id", orderUserId);

      if (profileError) {
        console.error("Failed to update user_profiles:", profileError);
      }
    }

    // B. Build Squad details if Study Squad plan
    let squadInviteCode: string | null = null;
    let squadMembers: any[] = [];

    if (isSquad) {
      const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
      let code = "";
      for (let i = 0; i < 4; i++) {
        code += chars.charAt(Math.floor(Math.random() * chars.length));
      }
      code += Math.floor(10 + Math.random() * 90).toString();
      squadInviteCode = code;

      // Fetch host info
      const { data: hostProfile } = await supabase
        .from("user_profiles")
        .select("username, display_name, profile_url")
        .eq("user_id", orderUserId)
        .maybeSingle();

      squadMembers = [
        {
          user_id: orderUserId,
          name: hostProfile?.display_name || "Squad Host",
          username: hostProfile?.username || "user",
          avatar_url: hostProfile?.profile_url || null,
          is_owner: true,
          role: "owner",
          joined_at: startedAt,
          slot_index: 0,
        },
      ];
    }

    // Fetch user profile for transaction audit
    const { data: userProfile } = await supabase
      .from("user_profiles")
      .select("username, display_name, profile_url")
      .eq("user_id", orderUserId)
      .maybeSingle();

    const ownName = userProfile?.display_name || userProfile?.username || "Time Chart User";

    // C. Upsert payment_transactions row (idempotent on razorpay_order_id)
    const txMetadata: Record<string, any> = {
      started_at: startedAt,
      expires_at: expiresAt,
      verified_via: "edge_function_verify_zero_trust",
      raw_plan_id: rawPlanId,
      canonical_plan_id: canonicalPlanId,
    };
    if (squadInviteCode) {
      txMetadata.invite_code = squadInviteCode;
    }

    const { error: txError } = await supabase
      .from("payment_transactions")
      .upsert({
        user_id: orderUserId,
        own_name: ownName,
        plan_id: canonicalPlanId,
        plan_type: planType,
        billing_cycle: billingCycle,
        amount_inr: amountINR,
        currency: "INR",
        razorpay_order_id: razorpay_order_id,
        razorpay_payment_id: razorpay_payment_id,
        razorpay_signature: razorpay_signature,
        status: "success",
        metadata: txMetadata,
        squad_members: isSquad ? squadMembers : [],
        updated_at: startedAt,
      }, { onConflict: "razorpay_order_id" });

    if (txError) {
      console.error("Failed to record payment_transactions:", txError);
    }

    console.log(`✅ Verified & provisioned ${canonicalPlanId} (${targetTier}) for user ${orderUserId}`);

    return new Response(
      JSON.stringify({
        verified: true,
        order_id: razorpay_order_id,
        payment_id: razorpay_payment_id,
        plan_id: canonicalPlanId,
        tier: targetTier,
        expires_at: expiresAt,
        badge: badgeType,
        squad_invite_code: squadInviteCode,
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (error: any) {
    console.error("Verification exception:", error);
    return new Response(JSON.stringify({ verified: false, error: error.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
