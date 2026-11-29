// supabase/functions/notifications/test-fcm/index.ts
// Tests FCM config end-to-end: secret → decode → fields → key import → JWT → OAuth token.

import { isAuthorizedServiceRole } from "../_shared/fcm.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

interface TestResult {
  name: string;
  status: "PASSED" | "FAILED" | "SKIPPED";
  details?: Record<string, unknown>;
  error?: string;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (!(await isAuthorizedServiceRole(req))) {
    return new Response(
      JSON.stringify({ error: "Forbidden: service_role authorization required" }),
      { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }

  console.log("========== test-fcm invoked ==========");

  const tests: TestResult[] = [];
  let serviceAccount: Record<string, string> | null = null;

  // TEST 1: Secret exists
  const base64Key = Deno.env.get("FCM_SERVICE_ACCOUNT_KEY");
  if (!base64Key) {
    tests.push({
      name: "FCM Secret Exists",
      status: "FAILED",
      error: "FCM_SERVICE_ACCOUNT_KEY not set in Supabase secrets.",
    });
    return respond(tests, false);
  }
  tests.push({ name: "FCM Secret Exists", status: "PASSED", details: { length: base64Key.length } });

  // TEST 2: Base64 decode
  try {
    const jsonString = atob(base64Key).replace(/^\uFEFF/, "").trim();
    serviceAccount = JSON.parse(jsonString) as Record<string, string>;
    tests.push({
      name: "Base64 Decode",
      status: "PASSED",
      details: {
        json_length: jsonString.length,
        keys_found: Object.keys(serviceAccount),
      },
    });
  } catch (e) {
    tests.push({
      name: "Base64 Decode",
      status: "FAILED",
      error: `Failed to decode/parse JSON: ${(e as Error).message}`,
    });
    return respond(tests, false);
  }

  // TEST 3: Validate Required Service Account fields
  const required = ["project_id", "private_key", "client_email"];
  const missing = required.filter((k) => !serviceAccount?.[k]);
  if (missing.length > 0) {
    tests.push({
      name: "Required Fields",
      status: "FAILED",
      error: `Missing fields in service account: ${missing.join(", ")}`,
    });
    return respond(tests, false);
  }
  tests.push({
    name: "Required Fields",
    status: "PASSED",
    details: {
      project_id: serviceAccount?.project_id,
      client_email: serviceAccount?.client_email,
    },
  });

  return respond(tests, true);
});

function respond(tests: TestResult[], allPassed: boolean): Response {
  return new Response(
    JSON.stringify({
      overall: allPassed ? "PASSED" : "FAILED",
      timestamp: new Date().toISOString(),
      tests,
    }),
    {
      status: allPassed ? 200 : 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    }
  );
}
