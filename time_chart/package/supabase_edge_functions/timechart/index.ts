// ==============================================================================
// FILE: supabase/functions/timechart/index.ts
// ARCHITECTURE: Universal Web Gateway & Deep Link Router for Time Chart
// ==============================================================================
//
// PURPOSE:
// Branded gateway for Time Chart (`/functions/v1/timechart/...`).
// Uses an HTTP 302 Found redirect with Android Intent and custom scheme.
// When tapped from WhatsApp, Telegram, or Chrome, Android immediately opens
// the Time Chart Flutter app at the exact resource. If the app is not
// installed, it gracefully redirects to Google Play Store!
// ==============================================================================

Deno.serve(async (req: Request) => {
  const url = new URL(req.url);

  // Parse path segments: /functions/v1/timechart/<type>/<id> or /timechart/<type>/<id>
  const segments = url.pathname.split("/").filter(Boolean);
  const routerIdx = segments.findIndex(
    (s) => s === "timechart" || s === "open"
  );
  const subSegments = routerIdx !== -1 ? segments.slice(routerIdx + 1) : segments;

  let targetType = subSegments[0] || url.searchParams.get("type") || "";
  let targetId = subSegments[1] || url.searchParams.get("id") || "";

  // Query parameter overrides
  const queryChat = url.searchParams.get("c") || url.searchParams.get("chat");
  const querySquad = url.searchParams.get("code") || url.searchParams.get("squad");
  const queryRef = url.searchParams.get("ref");

  if (queryChat) {
    targetType = "join";
    targetId = queryChat;
  } else if (querySquad) {
    targetType = "squad";
    targetId = querySquad;
  } else if (queryRef) {
    targetType = "download";
    targetId = queryRef;
  }

  // Construct target app scheme
  let deepLink = "timechart://";
  const userAgent = req.headers.get("user-agent") || "";
  const isAndroid = /android/i.test(userAgent);

  switch (targetType.toLowerCase()) {
    case "profile":
      deepLink = `timechart://profile/${targetId}`;
      break;

    case "post":
      deepLink = `timechart://post/${targetId}`;
      break;

    case "story":
      deepLink = `timechart://story/${targetId}`;
      break;

    case "task":
    case "day_task":
    case "weekly_task":
      deepLink = `timechart://task/${targetId}`;
      break;

    case "goal":
    case "long_goal":
      deepLink = `timechart://goal/${targetId}`;
      break;

    case "bucket":
    case "bucket_model":
      deepLink = `timechart://bucket/${targetId}`;
      break;

    case "diary":
    case "diary_entry":
      deepLink = `timechart://diary/${targetId}`;
      break;

    case "join":
    case "chat":
      deepLink = `timechart://join/${targetId}`;
      break;

    case "squad":
      deepLink = `timechart://squad/${targetId}`;
      break;

    case "verify":
      deepLink = `timechart://verify/${targetId}`;
      break;

    case "download":
      deepLink = `timechart://download?ref=${targetId}`;
      break;

    default:
      if (targetType) {
        deepLink = targetId ? `timechart://${targetType}/${targetId}` : `timechart://${targetType}`;
      }
      break;
  }

  // For Android browsers, use the standard intent URI so it launches the app
  // or falls back to Play Store automatically if not installed
  let redirectLocation = deepLink;
  if (isAndroid && targetType) {
    redirectLocation = `intent://${targetType}/${targetId}#Intent;scheme=timechart;package=com.timechart.app;S.browser_fallback_url=https%3A%2F%2Fplay.google.com%2Fstore%2Fapps%2Fdetails%3Fid%3Dcom.timechart.app;end`;
  }

  return new Response(null, {
    status: 302,
    headers: {
      "Location": redirectLocation,
      "Cache-Control": "no-cache, no-store, must-revalidate",
      "Access-Control-Allow-Origin": "*",
    },
  });
});
