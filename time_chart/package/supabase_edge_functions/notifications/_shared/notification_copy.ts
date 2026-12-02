// ================================================================
// FILE: supabase/functions/_shared/notification_copy.ts
// Canonical server-side formatting for notification Title & Body
// Single Source of Truth matching time_chart/lib/notifications/core/notification_tts_messages.dart
// & notification_text_registry.dart 100% word-for-word.
// ================================================================

export interface ModuleTypeInfo {
  module: string;
  emoji: string;
  typeLabel: string;
}

export const EXACT_NOTIFICATION_REGISTRY: Record<string, ModuleTypeInfo> = {
  // ── Bucket List ──
  bucket_morning_reminder: { module: "Bucket List", emoji: "🔭", typeLabel: "Morning Reminder" },
  bucket_deadline: { module: "Bucket List", emoji: "⏳", typeLabel: "Deadline Approaching" },
  bucket_milestone: { module: "Bucket List", emoji: "🚀", typeLabel: "Milestone" },
  bucket_status: { module: "Bucket List", emoji: "🏆", typeLabel: "Status Review" },
  bucket_reward_tier_earned: { module: "Bucket List", emoji: "🎁", typeLabel: "Reward Tier Earned" },
  bucket_completed: { module: "Bucket List", emoji: "🏆", typeLabel: "Goal Completed" },
  bucket_overdue_evening: { module: "Bucket List", emoji: "⏰", typeLabel: "Evening Review" },
  bucket_missed_year: { module: "Bucket List", emoji: "🗓️", typeLabel: "Year Review" },
  bucket_reminder: { module: "Bucket List", emoji: "🔭", typeLabel: "Reminder" },

  // ── Day Tasks ──
  day_task_reminder: { module: "Day Task", emoji: "🗓️", typeLabel: "Reminder" },
  day_task_started: { module: "Day Task", emoji: "🚀", typeLabel: "Started" },
  day_task_feedback_window: { module: "Day Task", emoji: "📝", typeLabel: "Midpoint Check" },
  day_task_verification_failed: { module: "Day Task", emoji: "⚠️", typeLabel: "Verification Failed" },
  day_task_overdue: { module: "Day Task", emoji: "⏰", typeLabel: "Overdue" },
  day_task_status: { module: "Day Task", emoji: "✅", typeLabel: "Status Summary" },

  // ── Diary ──
  diary_evening_reminder: { module: "Diary", emoji: "📔", typeLabel: "Evening Reminder" },
  diary_streak_milestone: { module: "Diary", emoji: "🔥", typeLabel: "Streak Milestone" },
  diary_locked_soon: { module: "Diary", emoji: "⏳", typeLabel: "Entry Locking Soon" },

  // ── Long Goals ──
  long_goal_deadline: { module: "Long Goal", emoji: "⏳", typeLabel: "Deadline Approaching" },
  long_goal_milestone: { module: "Long Goal", emoji: "🎯", typeLabel: "Milestone" },
  long_goal_reminder: { module: "Long Goal", emoji: "⏰", typeLabel: "Reminder" },
  long_goal_started: { module: "Long Goal", emoji: "🚀", typeLabel: "Started" },
  long_goal_feedback: { module: "Long Goal", emoji: "📝", typeLabel: "Feedback Check" },
  long_goal_overdue: { module: "Long Goal", emoji: "⚠️", typeLabel: "Overdue" },
  long_goal_status: { module: "Long Goal", emoji: "📊", typeLabel: "Status Summary" },
  long_goal_week_complete: { module: "Long Goal", emoji: "🎉", typeLabel: "Week Complete" },

  // ── Weekly Tasks ──
  weekly_task_reminder: { module: "Weekly Task", emoji: "📆", typeLabel: "Reminder" },
  weekly_task_started: { module: "Weekly Task", emoji: "🚀", typeLabel: "Started" },
  weekly_task_feedback: { module: "Weekly Task", emoji: "📝", typeLabel: "Feedback Check" },
  weekly_task_deadline: { module: "Weekly Task", emoji: "⏳", typeLabel: "Deadline Approaching" },
  weekly_task_status: { module: "Weekly Task", emoji: "📊", typeLabel: "Status Summary" },
  weekly_task_week_complete: { module: "Weekly Task", emoji: "🎉", typeLabel: "Week Complete" },

  // ── Chat ──
  chat_new_message: { module: "Chat", emoji: "💬", typeLabel: "New Message" },
  chat_message_reply: { module: "Chat", emoji: "↩️", typeLabel: "Direct Reply" },
  chat_message_reaction: { module: "Chat", emoji: "❤️", typeLabel: "Message Reaction" },
  chat_mention: { module: "Chat", emoji: "📣", typeLabel: "Chat Mention" },
  chat_invite_received: { module: "Chat", emoji: "✉️", typeLabel: "Invite Received" },
  chat_member_promoted: { module: "Chat", emoji: "🛡️", typeLabel: "Admin Promotion" },

  // ── Social ──
  social_new_reaction: { module: "Social", emoji: "❤️", typeLabel: "Reaction" },
  social_new_comment: { module: "Social", emoji: "💬", typeLabel: "Comment" },
  social_new_reply: { module: "Social", emoji: "↩️", typeLabel: "Reply" },
  social_post_mention: { module: "Social", emoji: "📣", typeLabel: "Post Mention" },
  social_post_repost: { module: "Social", emoji: "🔁", typeLabel: "Repost" },
  social_post_milestone: { module: "Social", emoji: "🔥", typeLabel: "Post Milestone" },
  social_new_follower: { module: "Social", emoji: "👤", typeLabel: "New Follower" },
  social_new_unfollower: { module: "Social", emoji: "👋", typeLabel: "Unfollowed" },
  social_follower_new_post: { module: "Social", emoji: "📢", typeLabel: "New Post" },
  social_follow_suggestion: { module: "Social", emoji: "✨", typeLabel: "Suggested For You" },
  mention: { module: "Social", emoji: "📣", typeLabel: "Mention" },

  // ── Stories ──
  story_new_from_following: { module: "Stories", emoji: "⚡", typeLabel: "New Story" },
  story_reaction: { module: "Stories", emoji: "❤️", typeLabel: "Story Reaction" },
  story_view_milestone: { module: "Stories", emoji: "🔥", typeLabel: "Story Milestone" },

  // ── System ──
  system_update: { module: "System", emoji: "✨", typeLabel: "App Update" },
  system_alert: { module: "System", emoji: "🚨", typeLabel: "Security Alert" },
  announcement: { module: "System", emoji: "📢", typeLabel: "Announcement" },
  maintenance: { module: "System", emoji: "🛠️", typeLabel: "Maintenance" },

  // ── Dashboard & Analytics ──
  dashboard_new_reward: { module: "Analytics", emoji: "🎁", typeLabel: "Reward Earned" },
  dashboard_streak_lost: { module: "Analytics", emoji: "💔", typeLabel: "Streak Broken" },
  dashboard_no_activity: { module: "Analytics", emoji: "🌅", typeLabel: "No Activity" },
  dashboard_streak_warning: { module: "Analytics", emoji: "🔥", typeLabel: "Streak Warning" },
  dashboard_streak_status: { module: "Analytics", emoji: "✅", typeLabel: "Streak Status" },
  dashboard_monthly_report: { module: "Analytics", emoji: "📊", typeLabel: "Monthly Report" },

  // ── Competition ──
  competition_new_follower: { module: "Competition", emoji: "👤", typeLabel: "New Challenger" },
  competition_new_unfollower: { module: "Competition", emoji: "👋", typeLabel: "Left Circle" },
  competition_added_as_member: { module: "Competition", emoji: "⚔️", typeLabel: "Added To Battle" },
  competition_no_opponents: { module: "Competition", emoji: "🎯", typeLabel: "No Opponents" },
  competition_empty_slots: { module: "Competition", emoji: "👥", typeLabel: "Open Slots" },
  competition_going_to_lose: { module: "Competition", emoji: "⚠️", typeLabel: "Rank Slipping" },
  competition_lost: { module: "Competition", emoji: "🛡️", typeLabel: "Battle Concluded" },
  competition_won: { module: "Competition", emoji: "🏆", typeLabel: "Battle Victory" },

  // ── Leaderboard ──
  leaderboard_top_100: { module: "Leaderboard", emoji: "🌟", typeLabel: "Top 100" },
  leaderboard_top100: { module: "Leaderboard", emoji: "🌟", typeLabel: "Top 100" },

  // ── Mentorship ──
  mentorship_request: { module: "Mentorship", emoji: "🎓", typeLabel: "Request" },
  mentorship_response: { module: "Mentorship", emoji: "🤝", typeLabel: "Response" },
  mentorship_encouragement: { module: "Mentorship", emoji: "🌟", typeLabel: "Encouragement" },
  mentee_milestone: { module: "Mentorship", emoji: "🚀", typeLabel: "Mentee Milestone" },
  expiry_warning: { module: "Mentorship", emoji: "⏳", typeLabel: "Expiring Soon" },
  expired: { module: "Mentorship", emoji: "🏁", typeLabel: "Concluded" },

  // ── Subscription & Monetization (Meaningful Full Names) ──
  // A. Sachet Micro-Pass Offers
  subscription_first_time_crunch_pass_offer: { module: "Trial Pass", emoji: "⚡", typeLabel: "₹9 First-Time Pass" },
  subscription_first_time_sprint_pass_offer: { module: "Trial Pass", emoji: "🚀", typeLabel: "₹19 Sprint Pass" },
  subscription_weekend_pass_offer: { module: "Weekend Pass", emoji: "⚡", typeLabel: "₹9 Micro-Pass" },
  subscription_pro_upgrade_offer: { module: "Upgrade", emoji: "✨", typeLabel: "Elevate To Pro" },

  // B. Feature & Limit Thresholds
  subscription_day_task_limit_approach: { module: "Upgrade", emoji: "🚀", typeLabel: "Day Task Limit Near" },
  subscription_day_task_limit_reached: { module: "Upgrade", emoji: "🚀", typeLabel: "Day Task Limit Reached" },
  subscription_weekly_task_limit_reached: { module: "Upgrade", emoji: "📅", typeLabel: "Weekly Task Limit" },
  subscription_long_goal_limit_reached: { module: "Upgrade", emoji: "🎯", typeLabel: "Long Goal Limit" },
  subscription_bucket_limit_reached: { module: "Upgrade", emoji: "🪣", typeLabel: "Bucket List Limit" },
  subscription_diary_limit_approach: { module: "Upgrade", emoji: "📔", typeLabel: "Diary Limit Near" },
  subscription_diary_limit_reached: { module: "Upgrade", emoji: "📔", typeLabel: "Unlock Diary" },
  subscription_community_limit_reached: { module: "Upgrade", emoji: "🌐", typeLabel: "Community Limit" },
  subscription_group_limit_reached: { module: "Upgrade", emoji: "👥", typeLabel: "Group Limit Reached" },
  subscription_competition_limit_reached: { module: "Upgrade", emoji: "⚔️", typeLabel: "Duel Limit Reached" },
  subscription_mentorship_limit_reached: { module: "Upgrade", emoji: "🎓", typeLabel: "Mentorship Limit" },
  subscription_social_post_limit_reached: { module: "Upgrade", emoji: "📝", typeLabel: "Daily Post Limit" },

  // C. Gamified Unlocks & Nudges
  subscription_streak_reward_unlocked: { module: "Reward", emoji: "🔥", typeLabel: "15-Day Pro Unlocked" },
  subscription_referral_reward_unlocked: { module: "Reward", emoji: "🎁", typeLabel: "30-Day Pro Unlocked" },
  subscription_streak_nudge: { module: "Streak", emoji: "🔥", typeLabel: "Unlock Diary" },

  // D. Subscription Lifecycle
  subscription_activated: { module: "Subscription", emoji: "🎉", typeLabel: "Pro Active" },
  subscription_expiry_warning: { module: "Subscription", emoji: "⏳", typeLabel: "Expiring Soon" },
  subscription_pass_expiring_soon: { module: "Subscription", emoji: "⌛", typeLabel: "Pass Expiring" },
  subscription_expired: { module: "Subscription", emoji: "🏁", typeLabel: "Plan Concluded" },
  subscription_payment_failed: { module: "Subscription", emoji: "⚠️", typeLabel: "Payment Failed" },

  // E. Advertisement & Sponsored Boosts
  subscription_post_boost_activated: { module: "Boost", emoji: "📈", typeLabel: "Post Boosted" },
  subscription_post_boost_expired: { module: "Boost", emoji: "📊", typeLabel: "Boost Concluded" },

  // Legacy Aliases
  subscription_first_time_crunch: { module: "Trial Pass", emoji: "⚡", typeLabel: "₹9 First-Time Pass" },
  subscription_first_time_sprint: { module: "Trial Pass", emoji: "🚀", typeLabel: "₹19 Sprint Pass" },
  subscription_weekend_pass: { module: "Weekend Pass", emoji: "⚡", typeLabel: "₹9 Micro-Pass" },
  subscription_pro_upgrade: { module: "Upgrade", emoji: "✨", typeLabel: "Elevate To Pro" },
  subscription_limit_approach: { module: "Upgrade", emoji: "🚀", typeLabel: "Day Task Limit Near" },
  subscription_limit_reached: { module: "Upgrade", emoji: "🚀", typeLabel: "Day Task Limit Reached" },
  subscription_expiry_warn: { module: "Subscription", emoji: "⏳", typeLabel: "Expiring Soon" },

  // ── Default ──
  default_type: { module: "Notification", emoji: "🔔", typeLabel: "Update" },
};

function humanize(raw: string): string {
  return raw
    .split("_")
    .filter(Boolean)
    .map((w) => w.charAt(0).toUpperCase() + w.slice(1))
    .join(" ");
}

export function resolveModuleAndType(type: string): ModuleTypeInfo {
  if (EXACT_NOTIFICATION_REGISTRY[type]) {
    return EXACT_NOTIFICATION_REGISTRY[type];
  }
  return { module: "Notification", emoji: "🔔", typeLabel: humanize(type) };
}

const KNOWN_MODULE_HEADERS = new Set([
  "bucket list",
  "day task",
  "weekly task",
  "long goal",
  "diary",
  "chat",
  "social",
  "stories",
  "system",
  "analytics",
  "dashboard",
  "competition",
  "leaderboard",
  "mentorship",
  "weekend pass",
  "trial pass",
  "upgrade",
  "streak",
  "reward",
  "subscription",
  "boost",
  "notification",
]);

const GENERIC_PLACEHOLDERS = new Set([
  "",
  "notification",
  "no title",
  "this item",
  "update",
  "reminder",
  "started",
  "overdue",
  "status",
  "status summary",
  "status review",
  "feedback check",
  "progress check",
  "midpoint check",
  "deadline approaching",
  "streak status",
]);

function stripLeadingEmoji(text: string): string {
  return (text || "")
    .replace(/^[\s\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]+/gu, "")
    .trim();
}

function isHeaderOrPlaceholder(candidate: string, typeInfo?: ModuleTypeInfo): boolean {
  const clean = stripLeadingEmoji(candidate).replace(/^\[[^\]]+\]\s*/, "").trim();
  const lower = clean.toLowerCase();
  if (GENERIC_PLACEHOLDERS.has(lower)) return true;
  if (typeInfo) {
    if (lower === typeInfo.module.toLowerCase() || lower === typeInfo.typeLabel.toLowerCase()) {
      return true;
    }
    if (
      lower === `${typeInfo.module.toLowerCase()} · ${typeInfo.typeLabel.toLowerCase()}` ||
      lower === `${typeInfo.module.toLowerCase()} • ${typeInfo.typeLabel.toLowerCase()}`
    ) {
      return true;
    }
  }
  if (clean.includes("·") || clean.includes("•")) {
    const firstPart = clean.split(/\s*[·•]\s*/)[0]?.trim().toLowerCase() ?? "";
    if (KNOWN_MODULE_HEADERS.has(firstPart)) return true;
  }
  return false;
}

export function extractCleanItemName(
  type: string,
  fallbackTitle: string = "",
  data: Record<string, unknown> = {}
): string {
  const info = EXACT_NOTIFICATION_REGISTRY[type];
  const d = data || {};
  const candidates = [
    fallbackTitle,
    d.item_name,
    d.itemName,
    d.task_name,
    d.taskName,
    d.goal_name,
    d.goalName,
    d.bucket_name,
    d.bucketName,
    d.sender_name,
    d.senderName,
    d.actor_name,
    d.actorName,
    d.partner_name,
    d.partnerName,
    d.mentor_name,
    d.mentorName,
    d.mentee_name,
    d.menteeName,
    d.group_name,
    d.groupName,
    d.community_name,
    d.communityName,
    d.battle_name,
    d.battleName,
    d.competition_name,
    d.competitionName,
    d.reward,
    d.name,
    d.title,
  ];
  for (const raw of candidates) {
    if (typeof raw !== "string") continue;
    const str = stripLeadingEmoji(raw).trim();
    if (str.length > 0 && !isHeaderOrPlaceholder(str, info)) {
      return str;
    }
  }
  if (type === "dashboard_streak_status" || type === "subscription_streak_nudge") {
    const days = Number(d.streak_days);
    if (Number.isFinite(days) && days >= 2) {
      return `${Math.trunc(days)}-Day Streak`;
    }
  }
  return "";
}

/**
 * Returns canonical title format strictly matching NotificationContentBuilder.formatTitle:
 * '{emoji} {itemName}' when an entity name exists, else '{emoji} {Module} · {TypeLabel}'.
 */
export function formatTitle(
  type: string,
  fallbackTitle: string = "",
  data: Record<string, unknown> = {}
): string {
  const { module, emoji, typeLabel } = resolveModuleAndType(type);
  const cleanItem = extractCleanItemName(type, fallbackTitle, data);
  if (cleanItem.length > 0) {
    return `${emoji} ${cleanItem}`;
  }
  return `${emoji} ${module} · ${typeLabel}`;
}

/**
 * Returns clean body string without corrupted self-quotes or redundant headers.
 */
export function cleanBody(body: string): string {
  let text = (body || "").trim();
  if (!text) return "";
  if (text.includes("\n")) {
    const lines = text.split("\n");
    if (lines[0].includes("·") || lines[0].includes("•")) {
      text = lines.slice(1).join("\n").trim();
    }
  }
  if (/^['"][^'"]*[·•][^'"]*['"]\s+/.test(text)) {
    return "";
  }
  return text;
}

function extractActor(t: string, d: Record<string, unknown>, fallback: string = "Someone"): string {
  const sender = ((d.sender_name || d.actor_name || d.user_name || d.partner_name) as string | undefined)?.trim();
  if (sender && sender.length > 0) return sender;
  if (t.length > 0 && t !== "this item" && t.toLowerCase() !== "chat" && t.toLowerCase() !== "social") {
    return t;
  }
  return fallback;
}

/**
 * Single source of truth for body templates, matching
 * time_chart/lib/notifications/core/notification_tts_messages.dart displayBody 100% word-for-word.
 */
export function formatBody(type: string, data: Record<string, unknown> = {}): string {
  const d = data || {};
  const { module, typeLabel } = resolveModuleAndType(type);
  const t = extractCleanItemName(type, "", d);
  const has = t.length > 0;
  const msg = formatCoreMessage(type, t, has, d);
  if (has) {
    return `${module} · ${typeLabel}\n${msg}`;
  }
  return msg;
}

function formatCoreMessage(
  type: string,
  t: string,
  has: boolean,
  d: Record<string, unknown>
): string {
  const actor = extractActor(t, d);
  const rank = d.rank ?? d.global_rank;
  const rankStr = rank != null ? `#${rank}` : "";

  switch (type) {
    // ── Bucket List ──
    case "bucket_morning_reminder":
      return has
        ? `Take one small step toward '${t}' today.`
        : "Take one small step toward your bucket list dream today.";
    case "bucket_completed":
      return has
        ? `Congratulations! You checked '${t}' off your bucket list.`
        : "Congratulations! You checked off a bucket list goal.";
    case "bucket_overdue_evening":
      return has
        ? `'${t}' is still open — take a quick look before your day ends.`
        : "Your bucket list goal is still open — review it before your day ends.";
    case "bucket_missed_year":
      return has
        ? `'${t}' wasn't completed this year. Roll it over to your upcoming goals.`
        : "An open bucket list goal wasn't completed this year — roll it into your new plan.";
    case "bucket_deadline":
      return has
        ? `Target date approaching for '${t}' — wrap up remaining milestones!`
        : "Target date approaching — wrap up your remaining bucket list milestones!";
    case "bucket_milestone":
      return has
        ? `Milestone reached on '${t}'! Keep the momentum going.`
        : "Bucket list milestone reached! Keep the momentum going.";
    case "bucket_status":
      return has
        ? `Review time for '${t}' — check your progress and set your next milestone.`
        : "Review time — check your bucket list progress and set your next milestone.";
    case "bucket_reminder":
      return has
        ? `Keep your dream '${t}' alive — pick one step to take today.`
        : "Keep your bucket list dream alive — pick one step to take today.";
    case "bucket_reward_tier_earned":
      return has
        ? `New reward tier unlocked for '${t}'! Tap to claim it.`
        : "New bucket list reward tier unlocked! Tap to claim it.";

    // ── Day Tasks ──
    case "day_task_reminder": {
      const rType = (d.reminder_type as string | undefined)?.toLowerCase();
      if (rType === "1h") {
        return has ? `Starts in 1 hour — get ready to begin '${t}'!` : "Your scheduled task starts in 1 hour — get ready to begin!";
      }
      if (rType === "30m") {
        return has ? `Starts in 30 minutes — get ready to begin '${t}'!` : "Your scheduled task starts in 30 minutes — get ready to begin!";
      }
      return has ? "Starts in 10 minutes — get ready to begin!" : "Your scheduled task starts in 10 minutes — get ready to begin!";
    }
    case "day_task_started":
      return has ? "Task has started — focus in and make great progress!" : "Your scheduled task has started — focus in and make great progress!";
    case "day_task_feedback_window":
      return "Halfway check — log a quick progress note to stay on track.";
    case "day_task_verification_failed":
      return has ? `Verification issue on '${t}' — review details to resolve it.` : "Task verification issue — review details to resolve it.";
    case "day_task_overdue":
      return "Past its scheduled time. Jump back in whenever you're ready!";
    case "day_task_status":
      return "Session concluded. Check your completion status and stats.";

    // ── Diary ──
    case "diary_evening_reminder":
      return "Take a few quiet minutes to capture your reflections in today's diary.";
    case "diary_streak_milestone":
      return "Streak milestone reached! Your journaling consistency is inspiring.";
    case "diary_locked_soon":
      return "Today's diary entry locks at midnight! Record your thoughts before time runs out.";

    // ── Long Goals ──
    case "long_goal_deadline": {
      const prefix = d.days_left != null ? `${d.days_left} days left — ` : "";
      return has
        ? `${prefix}Target deadline closing in — push through the final steps!`
        : `${prefix}Your long goal deadline is closing in — push through the final steps!`;
    }
    case "long_goal_milestone": {
      const pctText = d.percentage != null ? `${d.percentage}% milestone unlocked` : "Major milestone unlocked";
      return `${pctText}! You're moving closer to the finish line.`;
    }
    case "long_goal_reminder":
      return "Session starts soon — set up your workspace and goals.";
    case "long_goal_started":
      return "Session started. Time for deep, distraction-free work!";
    case "long_goal_feedback":
      return "How is your session going? Log a quick progress update to stay aligned.";
    case "long_goal_overdue":
      return "Missed a scheduled slot — reset your plan today to keep momentum alive.";
    case "long_goal_status":
      return "Session ended. Great focus and dedication today!";
    case "long_goal_week_complete":
      return "Weekly goal target accomplished! Outstanding consistency all week.";

    // ── Weekly Tasks ──
    case "weekly_task_reminder":
      return "Commitment starts soon — get ready for your weekly focus time.";
    case "weekly_task_started":
      return "Now underway! Stay focused and make every minute count.";
    case "weekly_task_feedback":
      return "Checking in — record a quick note on how you're progressing.";
    case "weekly_task_deadline":
      return "Deadline closing in — ensure your weekly checklist is complete!";
    case "weekly_task_status":
      return "Session concluded. Check your weekly progress breakdown.";
    case "weekly_task_week_complete":
      return "All weekly targets completed! You crushed your weekly plan.";

    // ── Chat ──
    case "chat_new_message":
      return `${actor} sent you a message — tap to open the chat.`;
    case "chat_message_reply": {
      const rawSnippet = ((d.message as string) || "to your message").trim();
      const snippet = rawSnippet.length > 0 ? rawSnippet : "to your message";
      return `${actor} replied: "${snippet}"`;
    }
    case "chat_message_reaction": {
      const reaction = (d.reaction as string) || "❤️";
      return `${actor} reacted ${reaction} to your message.`;
    }
    case "chat_mention":
      return `${actor} mentioned you in a chat — tap to see what was said.`;
    case "chat_invite_received":
      return `You received an invite to join '${t}' — tap to accept.`;
    case "chat_member_promoted":
      return `You are now an admin of '${t}' — manage members and settings.`;

    // ── Social ──
    case "social_new_reaction":
      return `${actor} reacted to your post! See the response on your feed.`;
    case "social_new_comment":
      return `${actor} commented on your post — tap to view and reply.`;
    case "social_new_reply":
      return `${actor} replied to your comment — tap to continue the conversation.`;
    case "social_post_mention":
    case "mention":
      return `${actor} tagged you in a post — check it out on your feed.`;
    case "social_post_repost":
      return `${actor} reposted your post to their feed!`;
    case "social_post_milestone": {
      const count = d.count ?? d.reactions_count;
      return count != null
        ? `Your post just reached ${count} reactions! 🔥`
        : "Your post reached a new milestone on Nova! 🔥";
    }
    case "social_new_follower":
      return `${actor} started following your journey! Tap to view their profile.`;
    case "social_new_unfollower":
      return `${actor} is no longer following. Stay focused on your personal growth!`;
    case "social_follower_new_post": {
      const rawSnippet = ((d.message as string) || "Check out their update").trim();
      const snippet = rawSnippet.length > 0 ? rawSnippet : "Check out their update";
      return `${actor} shared a new post: "${snippet}"`;
    }
    case "social_follow_suggestion":
      return "Discover inspiring peers on Nova with similar productivity goals! ✨";

    // ── Stories ──
    case "story_new_from_following":
      return `${actor} shared a new story. View it before it disappears!`;
    case "story_reaction":
      return `${actor} reacted to your story! ❤️`;
    case "story_view_milestone": {
      const count = d.count ?? d.views_count;
      return count != null
        ? `Your story reached ${count} views! 🔥`
        : "Your story reached a new view milestone! 🔥";
    }

    // ── System ──
    case "system_update":
      return "A new version of Time Chart is available with fresh features and improvements!";
    case "system_alert":
      return (d.message as string) || "Important account notice — tap to review security & system details.";
    case "announcement": {
      const title = t.length > 0 && t !== "this item" && t.toLowerCase() !== "announcement" ? t : "Stay tuned for new updates!";
      return `New Announcement: ${title}`;
    }
    case "maintenance":
      return "Scheduled server maintenance is coming up. Save your offline work in advance.";

    // ── Dashboard & Analytics ──
    case "dashboard_new_reward":
      return has
        ? `New reward earned: '${t}'! Visit your rewards showcase to view it.`
        : "New achievement reward earned! Visit your rewards showcase to claim it.";
    case "dashboard_streak_lost":
      return "Your previous streak ended. Today is day 1 of an even stronger new streak!";
    case "dashboard_no_activity": {
      const slot = String(d.time_of_day || d.slot || "").toLowerCase();
      if (slot === "12pm" || slot === "midday" || slot === "noon") {
        return "Midday check-in: No tasks scheduled today. Take a moment to plan your afternoon!";
      } else if (slot === "3pm" || slot === "afternoon") {
        return "Afternoon check-in: Still nothing planned today. Add a task to make afternoon progress!";
      } else if (slot === "5pm" || slot === "evening") {
        return "Evening check-in: No tasks logged today. Plan ahead for tomorrow or wrap up today's goals!";
      }
      return "Nothing scheduled today. Add some tasks to make the most of your day.";
    }
    case "dashboard_streak_warning":
      if (d.is_free_tier === true) {
        return "Your streak is at risk! Complete a scheduled task before midnight to protect your streak.";
      }
      return "Your streak is at risk! Complete a task or log your diary before midnight to keep it alive.";
    case "dashboard_streak_status": {
      const days = Number(d.streak_days);
      return Number.isFinite(days) && days >= 2
        ? `You're on a ${Math.trunc(days)}-day consistency streak! Keep building unstoppable momentum.`
        : "You are building strong consistency. Keep the momentum alive!";
    }
    case "dashboard_monthly_report":
      return "Your monthly performance report is ready! Discover your productivity insights.";

    // ── Competition ──
    case "competition_new_follower":
      return `${actor} added you to their competition circle — see their challenges.`;
    case "competition_new_unfollower":
      return `${actor} is no longer tracking you in their competition circle.`;
    case "competition_added_as_member":
      return has
        ? `You've been added to the battle '${t}'! View rules and challengers now.`
        : "You've been added to a competition battle! View rules and challengers now.";
    case "competition_no_opponents":
      return has
        ? `'${t}' currently has no opponents. Invite friends to start the challenge!`
        : "Your competition currently has no opponents. Invite friends to start the challenge!";
    case "competition_empty_slots":
      return has
        ? `'${t}' has open slots! Invite friends or challengers to fill the battle before it starts.`
        : "Your competition has open slots! Invite friends or challengers to fill the battle.";
    case "competition_going_to_lose":
      return has
        ? `Your rank is slipping in '${t}'! Complete scheduled tasks now to reclaim your lead.`
        : "Your competition rank is slipping! Complete scheduled tasks now to reclaim your lead.";
    case "competition_lost":
      return has
        ? `'${t}' battle concluded. Great effort — check the final leaderboard and prepare for the rematch!`
        : "Competition battle concluded. Great effort — check the final leaderboard!";
    case "competition_won":
      return has
        ? `Victory in '${t}'! You claimed 1st place and earned your reward. Tap to see the leaderboard.`
        : "Victory! You claimed 1st place and earned your reward. Tap to see the leaderboard.";

    // ── Leaderboard ──
    case "leaderboard_top_100":
    case "leaderboard_top100":
      return rankStr.length > 0
        ? `You're ranked ${rankStr} on the global leaderboard! Check the Top 100 standings.`
        : "You've ascended into the Top 100 on the global leaderboard!";

    // ── Mentorship ──
    case "mentorship_request":
      return `New mentorship request from ${actor} — review their learning goals.`;
    case "mentorship_response":
      return `Update on your mentorship with ${actor} — tap to view details.`;
    case "mentorship_encouragement":
      return `${actor} sent you a note of encouragement to fuel your journey!`;
    case "mentee_milestone":
      return `Mentee milestone: ${actor} just hit a major goal! Tap to congratulate them.`;
    case "expiry_warning":
      return `Mentorship with ${actor} expires in 24 hours. Schedule your final check-in.`;
    case "expired":
      return `Mentorship cycle with ${actor} has concluded. Review final takeaways and notes.`;

    // ── Subscription & Monetization (Meaningful Full Names) ──
    // A. Sachet Micro-Pass Offers
    case "subscription_first_time_crunch_pass_offer":
    case "subscription_first_time_crunch": {
      const price = (d.price as string) || "₹9";
      return `Big weekend goals? Unlock 24 hours of Pro with your exclusive first-time ${price} Crunch Pass — 1-tap UPI, no auto-debit!`;
    }
    case "subscription_first_time_sprint_pass_offer":
    case "subscription_first_time_sprint": {
      const price = (d.price as string) || "₹19";
      return `Ready for a breakthrough? Unlock 7 full days of Pro with your first-time ${price} Sprint Pass — unlimited tasks, Diary & Nova AI!`;
    }
    case "subscription_weekend_pass_offer":
    case "subscription_weekend_pass": {
      const price = (d.price as string) || "₹9";
      return `Fuel your weekend momentum! Get 24 hours of full Pro access with the ${price} Weekend Crunch Pass — 1-tap UPI, no auto-debit!`;
    }
    case "subscription_pro_upgrade_offer":
    case "subscription_pro_upgrade": {
      const price = (d.price as string) || "₹49/mo";
      return `Take your productivity to the next level. Upgrade to Time Chart Pro for unlimited tasks, Personal Diary, and full analytics for just ${price}.`;
    }

    // B. Feature & Limit Thresholds
    case "subscription_day_task_limit_approach":
    case "subscription_limit_approach": {
      const used = d.used_count ?? 8;
      const total = d.total_limit ?? 10;
      return `You've used ${used} of your ${total} weekly day tasks. Upgrade to Pro for unlimited tasks and deep focus.`;
    }
    case "subscription_day_task_limit_reached":
    case "subscription_limit_reached": {
      const used = (d.used_count as number) ?? 10;
      const total = (d.total_limit as number) ?? 10;
      return `Weekly free day task limit reached (${used}/${total} tasks)! Upgrade to Pro for unlimited daily tasks, Personal Diary, and Nova AI starting at ₹49/mo.`;
    }
    case "subscription_weekly_task_limit_reached": {
      const used = (d.used_count as number) ?? 1;
      const total = (d.total_limit as number) ?? 1;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `Weekly task limit reached (${used}/${total} active tasks)! Upgrade to ${planName} for more weekly planning power.`;
    }
    case "subscription_long_goal_limit_reached": {
      const used = (d.used_count as number) ?? 1;
      const total = (d.total_limit as number) ?? 1;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `Long-term goal limit reached (${used}/${total} active goals)! Upgrade to ${planName} to set and conquer ambitious multi-month milestones.`;
    }
    case "subscription_bucket_limit_reached": {
      const used = (d.used_count as number) ?? 1;
      const total = (d.total_limit as number) ?? 1;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `Bucket list limit reached (${used}/${total} active buckets)! Upgrade to ${planName} for unlimited dream categories.`;
    }
    case "subscription_diary_limit_approach": {
      const used = d.used_count ?? 12;
      const total = d.total_limit ?? 15;
      return `You've written ${used} of your ${total} monthly diary entries. Upgrade to Pro for unlimited journaling, audio reflections, and Nova AI.`;
    }
    case "subscription_diary_limit_reached": {
      const used = (d.used_count as number) ?? 15;
      const total = (d.total_limit as number) ?? 15;
      return `Monthly free diary limit reached (${used}/${total} entries). Upgrade to Pro for unlimited entries, audio memos, and Nova AI reflections.`;
    }
    case "subscription_community_limit_reached": {
      const suggested = (d.suggested_plan as string) || "pro";
      const planName =
        suggested === "creator_vip"
          ? "Creator VIP (₹199/mo)"
          : suggested === "ultimate"
          ? "Ultimate (₹99/mo)"
          : "Pro (₹49/mo)";
      return `Community creation requires ${planName}. Upgrade now to launch your public habit community and inspire members!`;
    }
    case "subscription_group_limit_reached": {
      const count = (d.created_groups as number) ?? (d.limit as number) ?? 2;
      const limit = (d.limit as number) ?? 2;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName =
        suggested === "creator_vip"
          ? "Creator VIP (₹199/mo)"
          : suggested === "ultimate"
          ? "Ultimate (₹99/mo)"
          : "Pro (₹49/mo)";
      return `Group limit reached (${count}/${limit} groups). Upgrade to ${planName} to create and lead more groups!`;
    }
    case "subscription_competition_limit_reached": {
      const active = (d.active_count as number) ?? 1;
      const limit = (d.limit as number) ?? 1;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `Active competition limit reached (${active}/${limit})! Upgrade to ${planName} for more challenges and tournaments.`;
    }
    case "subscription_mentorship_limit_reached": {
      const count = (d.connection_count as number) ?? 2;
      const limit = (d.limit as number) ?? 2;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName =
        suggested === "creator_vip"
          ? "Creator VIP (₹199/mo)"
          : suggested === "ultimate"
          ? "Ultimate (₹99/mo)"
          : "Pro (₹49/mo)";
      return `Mentorship limit reached (${count}/${limit} connections). Upgrade to ${planName} to connect with more mentors and mentees.`;
    }
    case "subscription_social_post_limit_reached": {
      const used = (d.used_count as number) ?? 2;
      const total = (d.total_limit as number) ?? 2;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `Daily post limit reached (${used}/${total} posts today)! Upgrade to ${planName} to share unlimited updates and insights with your community.`;
    }

    // C. Gamified Unlocks & Nudges
    case "subscription_streak_reward_unlocked":
      return "🎉 Consistency Champion! You've completed 7 days with AI verification. 15 Days of Pro Access have been unlocked for ₹0!";
    case "subscription_referral_reward_unlocked":
      return "🎁 Referral Milestone Achieved! 3 friends joined Time Chart. Enjoy 30 Days of Free Pro Access on us!";
    case "subscription_streak_nudge": {
      const days = d.streak_days ?? 3;
      return `${days}-day streak achieved! Reflect on your growth with Personal Diary on Time Chart Pro.`;
    }

    // D. Subscription Lifecycle
    case "subscription_activated": {
      const rawTier = (d.tier as string) || "pro";
      const tierName =
        rawTier === "creator_vip"
          ? "Creator & Mentor VIP"
          : rawTier === "ultimate"
          ? "Ultimate Elite"
          : "Pro Achiever";
      return `Welcome to Time Chart ${tierName}! You've unlocked Personal Diary, Unlimited Tasks, and Nova AI.`;
    }
    case "subscription_expiry_warning":
    case "subscription_expiry_warn": {
      const tierName = d.tier ? humanize(d.tier as string) : "Pro";
      return `Your ${tierName} access expires in 3 days. Renew to keep your Personal Diary and unlimited tasks active.`;
    }
    case "subscription_pass_expiring_soon": {
      const passName = (d.pass_name as string) || "Pro Pass";
      return `Your ${passName} expires in 2 hours! Wrap up your tasks or extend your pass to keep full access uninterrupted.`;
    }
    case "subscription_expired": {
      const tierName = d.tier ? humanize(d.tier as string) : "Pro";
      return `Your ${tierName} access has concluded. Your diary and goal history are safely stored for whenever you return.`;
    }
    case "subscription_payment_failed":
      return "Payment failed for your subscription renewal. Update your payment method to prevent losing Pro perks.";

    // E. Advertisement & Sponsored Boosts
    case "subscription_post_boost_activated": {
      const pkgName = (d.package_name as string) || "Boost";
      return `Your ${pkgName} is now active! Your post is being spotlighted across the community and discover feeds.`;
    }
    case "subscription_post_boost_expired": {
      const views = (d.impressions as number) ?? (d.views as number) ?? 0;
      return `Your post boost campaign has concluded with ${views} impressions! Check your analytics dashboard for detailed engagement.`;
    }

    default:
      return (d.message as string) || (d.body as string) || `You have a new notification for '${t}'.`;
  }
}

/**
 * Single source of truth for spoken (TTS) templates, matching
 * time_chart/lib/notifications/core/notification_tts_messages.dart spokenBody 100% word-for-word.
 */
export function formatSpokenBody(
  type: string,
  data: Record<string, unknown> = {},
  assistantName: string = "Nova"
): string {
  const d = data || {};
  const t = (
    (d.title ||
      d.task_name ||
      d.name ||
      d.bucket_name ||
      d.goal_name ||
      d.partner_name ||
      d.actor_name ||
      d.sender_name ||
      "this item") as string
  ).trim();
  const a = assistantName.trim() || "Nova";
  const actor = extractActor(t, d);
  const rank = d.rank ?? d.global_rank;

  switch (type) {
    // ── Bucket List ──
    case "bucket_morning_reminder":
      return `Good morning. This is ${a}. Don't forget your bucket list dream, ${t}. Even taking one small action today brings you closer.`;
    case "bucket_completed":
      return `Beautifully done! You have officially completed ${t} from your bucket list. Take a moment to celebrate this achievement!`;
    case "bucket_overdue_evening":
      return `As your day winds down, ${t} is still waiting on your bucket list. Whenever you're ready, take a moment to review it.`;
    case "bucket_missed_year":
      return `We didn't quite get to ${t} this year, and that's okay. We will carry it forward and make time for it soon.`;
    case "bucket_deadline":
      return `A timely reminder that the target date for ${t} is approaching soon. You have everything you need to cross the finish line.`;
    case "bucket_milestone":
      return `Incredible progress! You've just reached a major milestone on ${t}. Keep that wonderful momentum going.`;
    case "bucket_status":
      return `It is time to reflect on ${t}. Let's check where you stand and choose your next step.`;
    case "bucket_reminder":
      return `I was looking over your bucket list. ${t} is waiting for you whenever you are ready to take action.`;
    case "bucket_reward_tier_earned":
      return `Outstanding work! You've unlocked a new reward tier for ${t}. You've certainly earned it.`;

    // ── Day Tasks ──
    case "day_task_reminder":
      return `Hello! Your session for ${t} is starting in 10 minutes. Wrap up your current thoughts so you can transition smoothly.`;
    case "day_task_started":
      return `It's time. Your focused session for ${t} begins now. Let's bring full energy and get it done.`;
    case "day_task_feedback_window":
      return `You're at the halfway mark for ${t}. Take a quick moment to log your progress so far.`;
    case "day_task_verification_failed":
      return `I had a slight issue verifying your task ${t}. Whenever you have a moment, please check the details.`;
    case "day_task_overdue": {
      const isGeneric = t.toLowerCase() === "day task" || t.toLowerCase() === "overdue" || !t.trim();
      return isGeneric
        ? "Your task has slipped past its scheduled end time. Whenever you are ready to resume, I'm right here with you."
        : `${t} has slipped past its scheduled end time. Whenever you are ready to resume, I'm right here with you.`;
    }
    case "day_task_status":
      return `Your dedicated time for ${t} has wrapped up. Great effort today!`;

    // ── Diary ──
    case "diary_evening_reminder":
      return "Good evening. As your day winds down, take a few quiet moments to reflect and write in your diary.";
    case "diary_streak_milestone":
      return "Impressive dedication! You've reached a new streak milestone for your diary. Consistency like yours builds great habits.";
    case "diary_locked_soon":
      return "A quick reminder: today's diary entry will lock at midnight. Take a moment to record your thoughts before time runs out.";

    // ── Long Goals ──
    case "long_goal_deadline":
      return `The target date for ${t} is approaching. Stay steady and focused—you are closer than you think.`;
    case "long_goal_milestone":
      return `Thrilling news! You've unlocked a major milestone on ${t}. Celebrate this victory and keep going.`;
    case "long_goal_reminder":
      return `Your dedicated session for ${t} is just around the corner. Center your focus and get ready to dive in.`;
    case "long_goal_started":
      return `Your session for ${t} is now active. I believe in what you can achieve today. Let's begin.`;
    case "long_goal_feedback":
      return `Checking in on ${t}. Taking a quick moment to log your progress helps maintain strong momentum.`;
    case "long_goal_overdue":
      return `It looks like ${t} missed a session. That's okay—let's gracefully reset and get back on track today.`;
    case "long_goal_status":
      return `Your deep work session for ${t} is complete. Take a well-deserved break to recharge your mind.`;
    case "long_goal_week_complete":
      return `A flawless finish to the week for ${t}! Building long-term mastery requires this exact dedication. Super proud of you.`;

    // ── Weekly Tasks ──
    case "weekly_task_reminder":
      return `Your weekly slot for ${t} is coming up. I'll be right here to support you when you begin.`;
    case "weekly_task_started":
      return `${t} is officially underway. Find your flow, stay focused, and let's get to work.`;
    case "weekly_task_feedback":
      return `How is ${t} going? Take a brief moment to record your progress while it's fresh.`;
    case "weekly_task_deadline":
      return `The window to complete ${t} is narrowing. Let's find some time soon to finish your weekly checklist.`;
    case "weekly_task_status":
      return `Your session for ${t} has ended. Here's a quick summary of what you've accomplished.`;
    case "weekly_task_week_complete":
      return `You showed up for ${t} all week long. That steady effort is what creates massive long-term results.`;

    // ── Chat ──
    case "chat_new_message":
      return `You have a new message waiting from ${actor}.`;
    case "chat_message_reply":
      return `${actor} replied to your message.`;
    case "chat_message_reaction":
      return `${actor} reacted to your message.`;
    case "chat_mention":
      return `${actor} has mentioned you in a conversation. Whenever you have a moment, it might require your attention.`;
    case "chat_invite_received":
      return `An invitation has arrived. You have been asked to join ${t}.`;
    case "chat_member_promoted":
      return `You have been granted admin privileges for ${t}.`;

    // ── Social ──
    case "social_new_reaction":
      return `${actor} just interacted with your recent post.`;
    case "social_new_comment":
      return `${actor} has left a thoughtful comment on your post for you to review.`;
    case "social_new_reply":
      return `${actor} has replied to your comment, keeping the conversation beautifully alive.`;
    case "social_post_mention":
    case "mention":
      return `${actor} just brought you into the conversation. Take a look when you are ready.`;
    case "social_post_repost":
      return `${actor} found your post inspiring and reposted it to their feed.`;
    case "social_post_milestone": {
      const count = d.count ?? d.reactions_count;
      return count != null
        ? `Your recent post has now surpassed ${count} reactions. Great consistency!`
        : "Your recent post reached an exciting milestone on Nova. Great consistency!";
    }
    case "social_new_follower":
      return `Your ideas are resonating. ${actor} has just started following your journey.`;
    case "social_new_unfollower":
      return `${actor} has quietly unfollowed. Focus on the ones who stay and grow with you.`;
    case "social_follower_new_post":
      return `${actor} just shared a new update. Take a look on your feed.`;
    case "social_follow_suggestion":
      return "We've discovered peers on Nova with inspiring journeys. Tap to view your suggestions.";

    // ── Stories ──
    case "story_new_from_following":
      return `${actor} has posted a new 24-hour story. Catch up with their day.`;
    case "story_reaction":
      return `${actor} reacted to your story.`;
    case "story_view_milestone": {
      const count = d.count ?? d.views_count;
      return count != null
        ? `Your story has been viewed by ${count} people. Excellent reach!`
        : "Your story reached an exciting view milestone on Nova.";
    }

    // ── System ──
    case "system_update":
      return "I have an exciting update ready for the app. It will refine your experience whenever you are ready to install it.";
    case "system_alert":
      return "This is important. There is an account notice regarding your profile. Please review this to ensure your security.";
    case "announcement": {
      const title = t.length > 0 && t !== "this item" && t.toLowerCase() !== "announcement" ? t : "Stay tuned for new updates!";
      return `I have a brief announcement to share with you: ${title}.`;
    }
    case "maintenance":
      return "Please note that scheduled maintenance is approaching. The app will take a brief rest to improve its systems.";

    // ── Dashboard & Analytics ──
    case "dashboard_new_reward":
      return `Congratulations! You have earned a beautiful new reward—${t}. I hope this brings a smile to your face.`;
    case "dashboard_streak_lost":
      return "It appears our streak has gently come to a close. No matter—every day is a fresh canvas. Let's start a beautiful new streak today.";
    case "dashboard_no_activity": {
      const slot = String(d.time_of_day || d.slot || "").toLowerCase();
      if (slot === "12pm" || slot === "midday" || slot === "noon") {
        return "It's midday and your schedule is open. There's still plenty of time to set and accomplish a goal today.";
      } else if (slot === "3pm" || slot === "afternoon") {
        return "Good afternoon. You still have no tasks scheduled for today. There is plenty of time left to conquer a goal—let's plan a task together!";
      } else if (slot === "5pm" || slot === "evening") {
        return "Good evening. You didn't schedule any tasks today. Take a quick moment to review your day or plan ahead for tomorrow.";
      }
      return "Good morning. You have nothing scheduled for today yet. Consider adding some tasks to plan your day and stay on track.";
    }
    case "dashboard_streak_warning":
      return d.is_free_tier === true
        ? "Your streak is at risk tonight. Completing a scheduled task before midnight will protect your streak!"
        : "Your streak is at risk tonight. A quick task completion or diary entry before midnight will protect your streak!";
    case "dashboard_streak_status":
      return "Here is a look at your current streak. You are building something remarkable, day by day.";
    case "dashboard_monthly_report":
      return "Your monthly performance report is ready. Let's take a look at everything you achieved over the last month.";

    // ── Competition ──
    case "competition_new_follower":
      return `${actor} has brought you into their competition circle.`;
    case "competition_new_unfollower":
      return `${actor} is no longer tracking you in their competition circle.`;
    case "competition_added_as_member":
      return `Excellent! You have been warmly welcomed into the competition ${t}. Show them what you are capable of.`;
    case "competition_no_opponents":
      return `${t} is currently quite peaceful without opponents. Consider inviting a friend to spark some healthy rivalry.`;
    case "competition_empty_slots":
      return `There is still room in ${t}. Bringing in more challengers will make this battle truly engaging.`;
    case "competition_going_to_lose":
      return `I see your position softening in ${t}. Complete your tasks now to push back and reclaim your standing.`;
    case "competition_lost":
      return `${t} has drawn to a close. While it wasn't your victory this time, the resilience you built is entirely yours to keep.`;
    case "competition_won":
      return `A magnificent victory! You have officially won ${t} and claimed first place. Revel in this moment—you have absolutely earned it.`;

    // ── Leaderboard ──
    case "leaderboard_top_100":
    case "leaderboard_top100":
      return rank != null
        ? `Outstanding news! You are now ranked number ${rank} on the global leaderboard. Keep up the amazing work!`
        : "Outstanding news! You have ascended into the top 100 on the leaderboard. Your quiet dedication is speaking volumes.";

    // ── Mentorship ──
    case "mentorship_request":
      return `Someone is looking to learn from you. You have a new mentorship request from ${actor}.`;
    case "mentorship_response":
      return `A gentle update regarding your mentorship journey with ${actor}.`;
    case "mentorship_encouragement":
      return `${actor} has sent a heartfelt note of encouragement your way. Let their belief in you fuel your next step.`;
    case "mentee_milestone":
      return `A proud moment: your mentee, ${actor}, has just achieved a milestone. Your guidance is making a profound difference.`;
    case "expiry_warning":
      return `A quiet reminder that your mentorship window with ${actor} will gently close in 24 hours.`;
    case "expired":
      return `Your active mentorship period with ${actor} has concluded. The wisdom shared, however, will endure.`;

    // ── Subscription & Monetization ──
    case "subscription_first_time_crunch_pass_offer":
    case "subscription_first_time_crunch":
      return "Big goals for this weekend? Unlock 24 hours of Pro access with your exclusive first-time 9-rupee Crunch Pass. Instant UPI with no recurring auto-debit.";
    case "subscription_first_time_sprint_pass_offer":
    case "subscription_first_time_sprint":
      return "Ready for a breakthrough? Unlock 7 full days of Pro access with your first-time 19-rupee Sprint Pass. Unlimited tasks, personal diary, and Nova AI.";
    case "subscription_weekend_pass_offer":
    case "subscription_weekend_pass":
      return "Power up your weekend. Unlock 24 hours of Pro access with the 9-rupee Weekend Crunch Pass. Instant UPI with no recurring auto-debit.";
    case "subscription_pro_upgrade_offer":
    case "subscription_pro_upgrade":
      return "Take your productivity to the next level. Upgrade to Time Chart Pro for unlimited tasks, personal diary, and full analytics for just 49 rupees a month.";
    case "subscription_day_task_limit_approach":
    case "subscription_limit_approach": {
      const used = d.used_count ?? 8;
      const total = d.total_limit ?? 10;
      return `You have used ${used} of your ${total} weekly day tasks. Upgrading to Pro gives you unlimited daily tasks and deep focus whenever you need.`;
    }
    case "subscription_day_task_limit_reached":
    case "subscription_limit_reached": {
      const total = d.total_limit ?? 10;
      return `You have reached your weekly free day task limit of ${total} tasks. Upgrade to Pro for unlimited daily tasks, your personal diary, and Nova AI starting at 49 rupees a month.`;
    }
    case "subscription_weekly_task_limit_reached": {
      const total = d.total_limit ?? 1;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `You have reached your weekly task limit of ${total} active tasks. Upgrade to ${planName} to schedule and track more recurring weekly habits.`;
    }
    case "long_goal_limit_reached":
    case "subscription_long_goal_limit_reached": {
      const total = d.total_limit ?? 1;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `You have reached your active long goal limit of ${total}. Upgrade to ${planName} to plan and conquer multiple ambitious milestones.`;
    }
    case "subscription_bucket_limit_reached": {
      const total = d.total_limit ?? 1;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `You have reached your active bucket list limit of ${total}. Upgrade to ${planName} to add more life dreams and aspirational goals.`;
    }
    case "subscription_diary_limit_approach": {
      const used = d.used_count ?? 12;
      const total = d.total_limit ?? 15;
      return `You have written ${used} of your ${total} monthly diary entries. Upgrading to Pro gives you unlimited personal journaling and voice reflections.`;
    }
    case "subscription_diary_limit_reached": {
      const total = d.total_limit ?? 15;
      return `You have reached your monthly diary limit of ${total} entries. Upgrade to Pro for unlimited journaling, voice memos, and Nova AI reflections.`;
    }
    case "subscription_community_limit_reached": {
      const suggested = (d.suggested_plan as string) || "pro";
      const planName =
        suggested === "creator_vip"
          ? "Creator VIP (₹199/mo)"
          : suggested === "ultimate"
          ? "Ultimate (₹99/mo)"
          : "Pro (₹49/mo)";
      return `Creating a community requires an upgraded plan. Upgrade to ${planName} to build your community and inspire others.`;
    }
    case "subscription_group_limit_reached": {
      const limit = d.limit ?? 2;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName =
        suggested === "creator_vip"
          ? "Creator VIP (₹199/mo)"
          : suggested === "ultimate"
          ? "Ultimate (₹99/mo)"
          : "Pro (₹49/mo)";
      return `You have reached your group creation limit of ${limit}. Upgrade to ${planName} to create and lead more study batches and collaborative groups.`;
    }
    case "subscription_competition_limit_reached": {
      const limit = d.limit ?? 1;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `You have reached your active competition limit of ${limit}. Upgrade to ${planName} to participate in more challenges, duels, and tournaments.`;
    }
    case "subscription_mentorship_limit_reached": {
      const limit = d.limit ?? 2;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName =
        suggested === "creator_vip"
          ? "Creator VIP (₹199/mo)"
          : suggested === "ultimate"
          ? "Ultimate (₹99/mo)"
          : "Pro (₹49/mo)";
      return `You have reached your mentorship connection limit of ${limit}. Upgrade to ${planName} to expand your network and connect with more mentors and mentees.`;
    }
    case "subscription_social_post_limit_reached": {
      const total = d.total_limit ?? 2;
      const suggested = (d.suggested_plan as string) || "pro";
      const planName = suggested === "ultimate" ? "Ultimate (₹99/mo)" : "Pro (₹49/mo)";
      return `You have reached your daily post limit of ${total} posts. Upgrade to ${planName} to share unlimited updates with your community.`;
    }
    case "subscription_streak_reward_unlocked":
      return "Congratulations! You completed a seven-day verified streak. Fifteen days of full Pro access have been unlocked for you completely free.";
    case "subscription_referral_reward_unlocked":
      return "Fantastic news! Three friends have joined through your invite. You have unlocked thirty full days of free Pro access.";
    case "subscription_streak_nudge": {
      const days = d.streak_days ?? 3;
      return `Incredible! A ${days}-day streak achieved. You can now unlock your personal diary to reflect on your journey with Time Chart Pro.`;
    }
    case "subscription_activated": {
      const rawTier = (d.tier as string) || "pro";
      const tierName =
        rawTier === "creator_vip"
          ? "Creator & Mentor VIP"
          : rawTier === "ultimate"
          ? "Ultimate Elite"
          : "Pro Achiever";
      return `Welcome to Time Chart ${tierName}! You have unlocked your personal diary, unlimited tasks, and full Nova AI features. Let's make every moment count.`;
    }
    case "subscription_expiry_warning":
    case "subscription_expiry_warn": {
      const tier = d.tier ? humanize(d.tier as string) : "Pro";
      return `A gentle reminder that your ${tier} access will expire in 3 days. Renew now to keep your personal diary and unlimited tasks active.`;
    }
    case "subscription_pass_expiring_soon": {
      const passName = (d.pass_name as string) || "Pro Pass";
      return `Heads up! Your ${passName} will expire in two hours. Complete your priority tasks or extend your pass to stay in flow.`;
    }
    case "subscription_expired": {
      const tier = d.tier ? humanize(d.tier as string) : "Pro";
      return `Your ${tier} access has gently concluded. All your diary entries and goal history are securely preserved whenever you choose to return.`;
    }
    case "subscription_payment_failed":
      return "A quick notice: your subscription renewal payment was unsuccessful. Please update your payment method to ensure uninterrupted Pro access.";
    case "subscription_post_boost_activated": {
      const pkgName = (d.package_name as string) || "Boost";
      return `Great news! Your ${pkgName} is live. Your post is now being actively highlighted across the community and discover feeds.`;
    }
    case "subscription_post_boost_expired": {
      const views = (d.impressions as number) ?? (d.views as number) ?? 0;
      return `Your boost campaign has completed with ${views} impressions. Check your analytics to see how your audience engaged.`;
    }

    default:
      return has
        ? `Hello, this is Nova. You have an update regarding '${t}'.`
        : "Hello, this is Nova. You have a new update.";
  }
}