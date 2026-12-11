// ==============================================================================
// FILE: supabase/functions/voip/send-call-push/index.ts
// PURPOSE: High-Priority Data-Only VoIP Call Push for Android (FCM v1) & iOS (APNs/PushKit)
// RULES: ZERO Notification block. High-priority, TTL 45s, collapse_key = callId.
// ==============================================================================

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

interface CallPushBody {
  type: "incoming_call" | "call_cancelled";
  call_id: string;
  caller_id: string;
  caller_name: string;
  caller_avatar?: string;
  receiver_id: string;
  chat_id?: string;
  is_video?: boolean;
}

interface ServiceAccount {
  project_id: string;
  private_key: string;
  client_email: string;
}

function getServiceAccount(): ServiceAccount {
  const base64Key = Deno.env.get("FCM_SERVICE_ACCOUNT_KEY");
  if (!base64Key) throw new Error("FCM_SERVICE_ACCOUNT_KEY not set");
  try {
    const raw = atob(base64Key).replace(/^\uFEFF/, "").trim();
    return JSON.parse(raw) as ServiceAccount;
  } catch (e) {
    throw new Error(`Failed to parse FCM service account: ${(e as Error).message}`);
  }
}

let cachedToken: { token: string; expiresAt: number } | null = null;

async function getAccessToken(): Promise<string> {
  if (cachedToken && cachedToken.expiresAt > Date.now() + 5 * 60 * 1000) {
    return cachedToken.token;
  }
  const sa = getServiceAccount();
  const now = Math.floor(Date.now() / 1000);

  const b64u = (str: string) =>
    btoa(str).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

  const enc = new TextEncoder();
  const header = b64u(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const payload = b64u(
    JSON.stringify({
      iss: sa.client_email,
      sub: sa.client_email,
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
    })
  );

  const unsigned = `${header}.${payload}`;
  const pem = sa.private_key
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
  const sigB64 = b64u(String.fromCharCode(...new Uint8Array(sig)));
  const jwt = `${unsigned}.${sigB64}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });

  if (!res.ok) throw new Error(`OAuth token failed: ${await res.text()}`);
  const data = (await res.json()) as { access_token: string; expires_in: number };
  cachedToken = {
    token: data.access_token,
    expiresAt: Date.now() + (data.expires_in - 300) * 1000,
  };
  return cachedToken.token;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization") ?? req.headers.get("authorization");
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
      return new Response(JSON.stringify({ error: "Missing Authorization token" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const jwt = authHeader.slice(7).trim();
    if (!jwt) {
      return new Response(JSON.stringify({ error: "Invalid Authorization token" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const body = (await req.json()) as CallPushBody;
    const {
      type,
      call_id,
      caller_id,
      caller_name,
      caller_avatar = "",
      receiver_id,
      chat_id = "",
      is_video = false,
    } = body;

    if (!call_id || !receiver_id || !caller_id || !type) {
      return new Response(JSON.stringify({ error: "Missing required call parameters" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (type !== "incoming_call" && type !== "call_cancelled") {
      return new Response(JSON.stringify({ error: "Unsupported push type" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
    );

    const { data: userData, error: authErr } = await supabase.auth.getUser(jwt);
    if (authErr || !userData?.user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const authenticatedUserId = userData.user.id;

    if (type === "incoming_call" && authenticatedUserId !== caller_id) {
      return new Response(
        JSON.stringify({ error: "Forbidden: caller identity mismatch" }),
        {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    // Verify call session exists and links caller + receiver cleanly
    const { data: callSession, error: callErr } = await supabase
      .from("call_sessions")
      .select("id, caller_id, receiver_id, status")
      .eq("id", call_id)
      .maybeSingle();

    if (callErr || !callSession) {
      return new Response(JSON.stringify({ error: "Call session not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const isAuthorizedParticipant =
      (type === "incoming_call" &&
        authenticatedUserId === caller_id &&
        callSession.caller_id === authenticatedUserId &&
        callSession.receiver_id === receiver_id) ||
      (type === "call_cancelled" &&
        ((callSession.caller_id === authenticatedUserId &&
          callSession.receiver_id === receiver_id) ||
          (callSession.receiver_id === authenticatedUserId &&
            callSession.caller_id === receiver_id)));

    if (!isAuthorizedParticipant) {
      return new Response(
        JSON.stringify({ error: "Forbidden: not an active participant of call session" }),
        {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    // Reject stale ghost-ring incoming_call replays after a session has terminated
    const terminalStatuses = new Set([
      "ended",
      "rejected",
      "busy",
      "missed",
      "failed",
      "cancelled",
    ]);
    if (type === "incoming_call" && terminalStatuses.has(callSession.status)) {
      return new Response(
        JSON.stringify({ success: false, reason: "CALL_ALREADY_TERMINATED" }),
        {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    // Fetch active device tokens for recipient
    const { data: tokenRows, error: tokenErr } = await supabase
      .from("fcm_tokens")
      .select("token, platform")
      .eq("user_id", receiver_id)
      .eq("is_active", true);

    if (tokenErr || !tokenRows || tokenRows.length === 0) {
      console.log(`[CALL PUSH] No active tokens found for recipient ${receiver_id}`);
      return new Response(JSON.stringify({ success: false, reason: "NO_TOKENS" }), {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const accessToken = await getAccessToken();
    const sa = getServiceAccount();

    const pushPayloadData: Record<string, string> = {
      type,
      call_id,
      callId: call_id,
      id: call_id,
      caller_id,
      callerId: caller_id,
      caller_name,
      callerName: caller_name,
      caller_avatar: caller_avatar || "",
      callerAvatar: caller_avatar || "",
      receiver_id,
      receiverId: receiver_id,
      chat_id: chat_id || "",
      chatId: chat_id || "",
      is_video: String(is_video),
      isVideo: String(is_video),
      screen: "callScreen",
    };

    const validTokens = tokenRows.map((item) => item.token).filter(Boolean) as string[];
    const sendResults = await Promise.all(
      validTokens.map(async (token) => {
        // DATA-ONLY FCM Payload (Mandatory: NO notification block)
        const fcmMessage = {
          message: {
            token,
            data: pushPayloadData,
            android: {
              priority: "high",
              ttl: "45s",
              collapse_key: call_id,
            },
            apns: {
              headers: {
                "apns-priority": "10",
                "apns-push-type": "background",
                "apns-expiration": String(Math.floor(Date.now() / 1000) + 45),
                "apns-collapse-id": call_id,
              },
              payload: {
                aps: {
                  "content-available": 1,
                },
              },
            },
          },
        };

        try {
          const res = await fetch(
            `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
            {
              method: "POST",
              headers: {
                "Content-Type": "application/json",
                Authorization: `Bearer ${accessToken}`,
              },
              body: JSON.stringify(fcmMessage),
            }
          );

          if (res.ok) {
            return { token, success: true };
          }
          const errBody = await res.text();
          console.error(`[CALL PUSH] Send failed for token: ${errBody}`);
          return { token, success: false, error: errBody };
        } catch (sendErr) {
          return {
            token,
            success: false,
            error: (sendErr as Error).message,
          };
        }
      })
    );

    return new Response(
      JSON.stringify({
        success: true,
        dispatched: sendResults.filter((r) => r.success).length,
        total: sendResults.length,
      }),
      {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  } catch (err) {
    console.error("[CALL PUSH ERROR]", err);
    return new Response(
      JSON.stringify({ error: "Internal server error" }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  }
});

