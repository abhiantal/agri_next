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

  // Strip control characters and URI delimiter fragments to prevent header/Intent injection
  const sanitizeSegment = (val: string): string =>
    val.replace(/[\r\n\0#?;\s]/g, "").trim();

  targetType = sanitizeSegment(targetType);
  targetId = sanitizeSegment(targetId);

  // Construct target app scheme
  let normalizedType = targetType.toLowerCase();
  let deepLink = "timechart://";
  const userAgent = req.headers.get("user-agent") || "";
  const isAndroid = /android/i.test(userAgent);
  const safeId = encodeURIComponent(targetId);

  switch (normalizedType) {
    case "profile":
      normalizedType = "profile";
      deepLink = `timechart://profile/${safeId}`;
      break;

    case "post":
      normalizedType = "post";
      deepLink = `timechart://post/${safeId}`;
      break;

    case "story":
      normalizedType = "story";
      deepLink = `timechart://story/${safeId}`;
      break;

    case "task":
    case "day_task":
    case "weekly_task":
      normalizedType = "task";
      deepLink = `timechart://task/${safeId}`;
      break;

    case "goal":
    case "long_goal":
      normalizedType = "goal";
      deepLink = `timechart://goal/${safeId}`;
      break;

    case "bucket":
    case "bucket_model":
      normalizedType = "bucket";
      deepLink = `timechart://bucket/${safeId}`;
      break;

    case "diary":
    case "diary_entry":
      normalizedType = "diary";
      deepLink = `timechart://diary/${safeId}`;
      break;

    case "join":
    case "chat":
      normalizedType = "join";
      deepLink = `timechart://join/${safeId}`;
      break;

    case "squad":
      normalizedType = "squad";
      deepLink = `timechart://squad/${safeId}`;
      break;

    case "verify":
      normalizedType = "verify";
      deepLink = `timechart://verify/${safeId}`;
      break;

    case "download":
      normalizedType = "download";
      deepLink = safeId ? `timechart://download?ref=${safeId}` : "timechart://download";
      break;

    default:
      if (targetType) {
        deepLink = safeId ? `timechart://${normalizedType}/${safeId}` : `timechart://${normalizedType}`;
      }
      break;
  }

  // For Android browsers, use the standard intent URI derived from normalized deepLink
  // so legacy aliases (e.g. long_goal, day_task, chat) match AndroidManifest & GoRouter.
  let redirectLocation = deepLink;
  if (isAndroid && targetType) {
    const intentPath = deepLink.replace(/^timechart:\/\//, "");
    redirectLocation = `intent://${intentPath}#Intent;scheme=timechart;package=com.timechart.app;S.browser_fallback_url=https%3A%2F%2Fplay.google.com%2Fstore%2Fapps%2Fdetails%3Fid%3Dcom.timechart.app;end`;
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
