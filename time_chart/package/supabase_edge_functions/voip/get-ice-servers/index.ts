// ==============================================================================
// FILE: supabase/functions/voip/get-ice-servers/index.ts
// PURPOSE: Authenticated ICE / STUN / TURN Server Discovery for WebRTC Calling
// ==============================================================================

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

interface IceServerConfig {
  urls: string | string[];
  username?: string;
  credential?: string;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    // 1. Verify User Authentication via Supabase JWT
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(JSON.stringify({ error: "Missing authorization header" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError || !user) {
      return new Response(JSON.stringify({ error: "Unauthorized access" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // 2. Build High-Reliability STUN + Dynamic TURN Configuration
    // Primary Google STUN servers (fast, reliable STUN resolution)
    const iceServers: IceServerConfig[] = [
      {
        urls: [
          "stun:stun.l.google.com:19302",
          "stun:stun1.l.google.com:19302",
        ],
      },
    ];

    // Read TURN server environment variables (supports Cloudflare Calls, Metered, Twilio, or self-hosted coturn)
    const turnUrlsRaw = Deno.env.get("TURN_SERVER_URLS");
    const turnUsername = Deno.env.get("TURN_USERNAME");
    const turnCredential = Deno.env.get("TURN_CREDENTIAL");

    if (turnUrlsRaw && turnUsername && turnCredential) {
      const urls = turnUrlsRaw.split(",").map((u) => u.trim()).filter(Boolean);
      if (urls.length > 0) {
        iceServers.push({
          urls,
          username: turnUsername,
          credential: turnCredential,
        });
      }
    } else {
      // Optional fallback: Metered / Cloudflare API token if dynamic TURN is configured
      const meteredApiKey = Deno.env.get("METERED_API_KEY");
      if (meteredApiKey) {
        try {
          const meteredRes = await fetch(
            `https://${Deno.env.get("METERED_APP_NAME") || "timechart"}.metered.live/api/v1/turn/credentials?apiKey=${meteredApiKey}`
          );
          if (meteredRes.ok) {
            const dynamicServers = await meteredRes.json();
            if (Array.isArray(dynamicServers)) {
              for (const s of dynamicServers) {
                if (s.urls) {
                  iceServers.push(s);
                }
              }
            }
          }
        } catch (meteredErr) {
          console.warn("[ICE] Metered dynamic credential fetch failed:", meteredErr);
        }
      }
    }

    return new Response(
      JSON.stringify({
        iceServers,
        ttl: 3600,
        userId: user.id,
      }),
      {
        status: 200,
        headers: {
          ...corsHeaders,
          "Content-Type": "application/json",
          "Cache-Control": "private, max-age=1800",
        },
      }
    );
  } catch (err) {
    console.error("[ICE ERROR]", err);
    return new Response(
      JSON.stringify({
        error: "Unable to retrieve ICE configuration",
        // Still provide fallback STUN on server error so basic P2P calls connect
        iceServers: [
          { urls: ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"] },
        ],
      }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  }
});

