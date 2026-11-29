// ============================================================
// SUPABASE EDGE FUNCTION: create-razorpay-order
// PURPOSE: Server-side Razorpay order creation with strictly enforced
//          catalog pricing to prevent client-side price tampering.
// ============================================================

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { timingSafeEqual } from "node:crypto";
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

// Strict Server-Side Pricing Catalog (INR) matching Subscription_And_Monetization.md
const PLAN_CATALOG: Record<string, { monthly: number; annual?: number }> = {
  // 1. Sachet Passes
  pass_24h: { monthly: 9 },
  crunch_pass: { monthly: 9 },
  pass_7d: { monthly: 19 },
  sprint_pass: { monthly: 19 },
  // 2. Main Plans
  pro: { monthly: 49, annual: 399 },
  pro_achiever: { monthly: 49, annual: 399 },
  ultimate: { monthly: 99, annual: 799 },
  ultimate_elite: { monthly: 99, annual: 799 },
  creator_vip: { monthly: 199, annual: 1599 },
  vip: { monthly: 199, annual: 1599 },
  study_squad: { monthly: 299, annual: 2399 },
  squad: { monthly: 299, annual: 2399 },
  // 3. Advertisement Boost Packages
  boost_basic_3d: { monthly: 29 },
  boost_weekly_7d: { monthly: 59 },
  boost_super_15d: { monthly: 99 },
};

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

async function resolveCanonicalUser(
  supabase: any,
  identifier: string
): Promise<{ userId: string | null; email?: string; error?: string }> {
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

  // 2. Search in auth.users by email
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

  return {
    userId: null,
    error: `No Time Chart account found matching "${trimmed}". Please create an account in the Time Chart app first or check your email spelling.`,
  };
}

function resolvePlanType(canonicalPlanId: string): string {
  if (canonicalPlanId === "study_squad") return "study_squad";
  if (canonicalPlanId.startsWith("pass_")) return "pass";
  if (canonicalPlanId.startsWith("boost_")) return "boost";
  return "subscription";
}

async function constantTimeEqual(a: string, b: string): Promise<boolean> {
  const enc = new TextEncoder();
  const [da, db] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(a)),
    crypto.subtle.digest("SHA-256", enc.encode(b)),
  ]);
  return timingSafeEqual(new Uint8Array(da), new Uint8Array(db));
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    if (!supabaseUrl || !supabaseServiceKey) {
      throw new Error("Supabase environment secrets not configured");
    }
    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    // 1. Verify caller Bearer JWT or service_role secret
    const authHeader = req.headers.get("authorization") ?? req.headers.get("Authorization") ?? "";
    const bearerToken = authHeader.startsWith("Bearer ") ? authHeader.slice(7).trim() : "";
    if (!bearerToken) {
      return new Response(JSON.stringify({ error: "Authentication required" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const isServiceCaller = await constantTimeEqual(bearerToken, supabaseServiceKey);
    let authUserId: string | null = null;
    if (!isServiceCaller) {
      const { data: userData, error: userErr } = await supabase.auth.getUser(bearerToken);
      if (userErr || !userData?.user?.id) {
        return new Response(JSON.stringify({ error: "Invalid or expired session token" }), {
          status: 401,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      authUserId = userData.user.id;
    }

    const { plan_id, billing_cycle = "monthly", user_id } = await req.json();

    const rawIdentifier = (user_id ?? authUserId ?? "").toString().trim();
    if (!rawIdentifier) {
      return new Response(JSON.stringify({ error: "user_id or authenticated session is required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const plan = PLAN_CATALOG[plan_id];
    if (!plan) {
      return new Response(JSON.stringify({ error: `Invalid plan specified: ${plan_id}` }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const canonicalPlan = normalizePlanId(plan_id);
    const planType = resolvePlanType(canonicalPlan);
    const requestedCycle = billing_cycle?.toString().trim() || "monthly";
    if (!["monthly", "annual", "one_time"].includes(requestedCycle)) {
      return new Response(JSON.stringify({ error: `Invalid billing_cycle: ${billing_cycle}` }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const effectiveCycle = (planType === "pass" || planType === "boost") ? "one_time" : requestedCycle;

    // Resolve user identifier to canonical auth UUID
    const userResolution = await resolveCanonicalUser(supabase, rawIdentifier);
    if (!userResolution.userId) {
      return new Response(
        JSON.stringify({ error: userResolution.error || "User account not found." }),
        {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    const canonicalUserId = userResolution.userId;

    if (authUserId && canonicalUserId.toLowerCase() !== authUserId.toLowerCase()) {
      return new Response(
        JSON.stringify({ error: "Forbidden: Caller does not match target user_id." }),
        {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    // Strict First-Time Trial Pass Enforcement:
    // The ₹9 Crunch Pass and ₹19 Sprint Pass are one-time trial intro offers ONLY.
    // Free ₹0 streak/referral rewards do not disqualify starter pass eligibility.
    if (canonicalPlan === "pass_24h" || canonicalPlan === "pass_7d") {
      const { data: pastOrders } = await supabase
        .from("payment_transactions")
        .select("id")
        .eq("user_id", canonicalUserId)
        .eq("status", "success")
        .in("plan_type", ["pass", "subscription"])
        .gt("amount_inr", 0)
        .limit(1);

      if (pastOrders && pastOrders.length > 0) {
        return new Response(
          JSON.stringify({
            error: "The ₹9 Crunch Pass and ₹19 Sprint Pass are single-use first-time trial offers. Please choose a standard monthly or annual plan.",
          }),
          {
            status: 403,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          }
        );
      }
    }

    // Determine strict price in INR
    const priceINR = effectiveCycle === "annual" && plan.annual ? plan.annual : plan.monthly;
    const amountInPaise = priceINR * 100;

    const keyId = Deno.env.get("RAZORPAY_KEY_ID");
    const keySecret = Deno.env.get("RAZORPAY_KEY_SECRET");

    if (!keyId || !keySecret) {
      throw new Error("Razorpay API credentials not configured in Supabase environment secrets");
    }

    const authHeaderRzp = "Basic " + btoa(`${keyId}:${keySecret}`);

    const rzpResponse = await fetch("https://api.razorpay.com/v1/orders", {
      method: "POST",
      headers: {
        Authorization: authHeaderRzp,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        amount: amountInPaise,
        currency: "INR",
        receipt: `rcpt_${Date.now()}`,
        notes: {
          user_id: canonicalUserId,
          account_identifier: rawIdentifier,
          plan_id: canonicalPlan,
          plan_type: planType,
          raw_plan_id: plan_id,
          billing_cycle: effectiveCycle,
        },
      }),
    });

    const orderData = await rzpResponse.json();

    if (!rzpResponse.ok) {
      return new Response(JSON.stringify({ error: orderData }), {
        status: rzpResponse.status,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(
      JSON.stringify({
        order_id: orderData.id,
        amount: orderData.amount,
        currency: orderData.currency,
        plan_id: canonicalPlan,
        key_id: keyId,
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (error: any) {
    return new Response(JSON.stringify({ error: error.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
