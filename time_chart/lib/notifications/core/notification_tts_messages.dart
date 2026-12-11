// lib/notifications/core/notification_tts_messages.dart
//
// Central place for both visual (display) and spoken (TTS) text for every
// notification type in the app.
//
// Design notes:
//  - `displayBody` is what shows in the notification tray and alarm banners —
//    crafted to be scannable, motivating, and information-first.
//  - `spokenBody` is what Nova AI speaks aloud during alarms and voice readout.
//    Crafted to sound empathetic, supportive, inspiring, and natural.
//  - Kept 100% synchronized with notification_copy.ts on the server.

import 'notification_content_builder.dart';

class NotificationMessageStrings {
  final String displayBody;
  final String spokenBody;

  const NotificationMessageStrings(this.displayBody, this.spokenBody);
}

class NotificationTtsMessages {
  NotificationTtsMessages._();

  static final RegExp _selfQuotedHeaderPattern = RegExp(
    r"""^['"\u2018\u2019\u201C\u201D][^'"\u2018\u2019\u201C\u201D]*[·•][^'"\u2018\u2019\u201C\u201D]*['"\u2018\u2019\u201C\u201D]""",
  );

  static bool _hasSelfQuotedHeader(String b) =>
      _selfQuotedHeaderPattern.hasMatch(b.trim());

  static bool _hasEntity(String t) {
    final trimmed = t.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.toLowerCase() == 'this item') return false;
    return !NotificationContentBuilder.isHeaderOrPlaceholder(trimmed);
  }

  static NotificationMessageStrings getStrings({
    required String typeValue,
    required String title,
    String body = '',
    Map<String, dynamic> extra = const {},
    String assistantName = 'Nova',
  }) {
    final builder = _messages[typeValue];
    final cleanRawTitle = NotificationContentBuilder.stripLeadingEmoji(title);
    final hasValidEntity = _hasEntity(cleanRawTitle);
    final cleanTitle = hasValidEntity ? cleanRawTitle : 'this item';
    final cleanBody = NotificationContentBuilder.sanitizeContent(body);
    final name = assistantName.trim().isEmpty ? 'Nova' : assistantName.trim();
    if (builder != null) {
      return builder(cleanTitle, cleanBody, extra, name);
    }
    return _fallback(cleanTitle, cleanBody, name);
  }

  static NotificationMessageStrings _fallback(
    String title,
    String body, [
    String assistantName = 'Nova',
  ]) {
    final hasEntity = _hasEntity(title);
    if (body.isEmpty) {
      return NotificationMessageStrings(
        hasEntity
            ? "You have a new update regarding $title."
            : "You have a new update.",
        hasEntity
            ? "Here's a quick update for you regarding $title."
            : "Here's a quick update for you from $assistantName.",
      );
    }
    return NotificationMessageStrings(body, hasEntity ? "$title. $body" : body);
  }

  static String _extractActor(
    String t,
    Map<String, dynamic> e, {
    String fallback = 'Someone',
  }) {
    final sender =
        (e['sender_name'] ??
                e['actor_name'] ??
                e['user_name'] ??
                e['partner_name'])
            ?.toString()
            .trim();
    if (sender != null && sender.isNotEmpty) return sender;
    if (t.isNotEmpty &&
        t != 'this item' &&
        t.toLowerCase() != 'chat' &&
        t.toLowerCase() != 'social') {
      return t;
    }
    return fallback;
  }

  static final Map<
    String,
    NotificationMessageStrings Function(
      String title,
      String body,
      Map<String, dynamic> extra,
      String a,
    )
  >
  _messages = {
    // ── Bucket List ──────────────────────────────────────────────
    'bucket_morning_reminder': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty &&
                !b.contains('starts soon') &&
                !b.toLowerCase().contains('nudge') &&
                !b.toLowerCase().contains('morning reminder')
            ? b
            : (has
                  ? "Take one small step toward '$t' today."
                  : "Take one small step toward your bucket list dream today."),
        has
            ? "Good morning. This is $a. Don't forget your bucket list dream, $t. Even taking one small action today brings you closer."
            : "Good morning. This is $a. Take one small action toward your bucket list dreams today.",
      );
    },
    'bucket_completed': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "Congratulations! You checked '$t' off your bucket list."
                  : "Congratulations! You checked off a bucket list goal."),
        has
            ? "Beautifully done! You have officially completed $t from your bucket list. Take a moment to celebrate this achievement!"
            : "Beautifully done! You have completed a bucket list goal. Take a moment to celebrate this achievement!",
      );
    },
    'bucket_overdue_evening': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "'$t' is still open — take a quick look before your day ends."
                  : "Your bucket list goal is still open — review it before your day ends."),
        has
            ? "As your day winds down, $t is still waiting on your bucket list. Whenever you're ready, take a moment to review it."
            : "As your day winds down, a bucket list dream is still waiting for you. Take a moment to review it.",
      );
    },
    'bucket_missed_year': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "'$t' wasn't completed this year. Roll it over to your upcoming goals."
                  : "An open bucket list goal wasn't completed this year — roll it into your new plan."),
        has
            ? "We didn't quite get to $t this year, and that's okay. We will carry it forward and make time for it soon."
            : "Some goals carry forward into a new year. Let's roll them over and make time for them soon.",
      );
    },
    'bucket_deadline': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty && !b.contains('starts soon')
            ? b
            : (has
                  ? "Target date approaching for '$t' — wrap up remaining milestones!"
                  : "Target date approaching — wrap up your remaining bucket list milestones!"),
        has
            ? "A timely reminder that the target date for $t is approaching soon. You have everything you need to cross the finish line."
            : "A timely reminder that your bucket list target date is approaching soon.",
      );
    },
    'bucket_milestone': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "Milestone reached on '$t'! Keep the momentum going."
                  : "Bucket list milestone reached! Keep the momentum going."),
        has
            ? "Incredible progress! You've just reached a major milestone on $t. Keep that wonderful momentum going."
            : "Incredible progress! You've reached a major bucket list milestone.",
      );
    },
    'bucket_status': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "Review time for '$t' — check your progress and set your next milestone."
                  : "Review time — check your bucket list progress and set your next milestone."),
        has
            ? "It is time to reflect on $t. Let's check where you stand and choose your next step."
            : "It is time to reflect on your bucket list progress and choose your next step.",
      );
    },
    'bucket_reminder': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty && !b.contains('starts soon')
            ? b
            : (has
                  ? "Keep your dream '$t' alive — pick one step to take today."
                  : "Keep your bucket list dream alive — pick one step to take today."),
        has
            ? "I was looking over your bucket list. $t is waiting for you whenever you are ready to take action."
            : "Your bucket list is waiting for you whenever you are ready to take action.",
      );
    },
    'bucket_reward_tier_earned': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "New reward tier unlocked for '$t'! Tap to claim it."
                  : "New bucket list reward tier unlocked! Tap to claim it."),
        has
            ? "Outstanding work! You've unlocked a new reward tier for $t. You've certainly earned it."
            : "Outstanding work! You've unlocked a new bucket list reward tier.",
      );
    },

    // ── Day Tasks ────────────────────────────────────────────────
    'day_task_reminder': (t, b, e, a) {
      final bool has = _hasEntity(t);
      final String reminderType = (e['reminder_type'] ?? '')
          .toString()
          .toLowerCase();
      final bool cleanCustomBody =
          b.isNotEmpty &&
          !b.contains('Almost time!') &&
          !b.contains('starts soon') &&
          !_hasSelfQuotedHeader(b);
      if (reminderType == '1h') {
        return NotificationMessageStrings(
          cleanCustomBody
              ? b
              : (has
                    ? "Starts in 1 hour — get ready to begin '$t'!"
                    : "Your scheduled task starts in 1 hour — get ready to begin!"),
          has
              ? "Hello! Your session for $t is starting in 1 hour. Wrap up your current thoughts so you can transition smoothly."
              : "Hello! Your scheduled task starts in 1 hour. Wrap up and get ready to begin.",
        );
      } else if (reminderType == '30m') {
        return NotificationMessageStrings(
          cleanCustomBody
              ? b
              : (has
                    ? "Starts in 30 minutes — get ready to begin '$t'!"
                    : "Your scheduled task starts in 30 minutes — get ready to begin!"),
          has
              ? "Hello! Your session for $t is starting in 30 minutes. Get ready to begin."
              : "Hello! Your scheduled task starts in 30 minutes. Get ready to begin.",
        );
      }
      return NotificationMessageStrings(
        cleanCustomBody
            ? b
            : (has
                  ? "Starts in 10 minutes — get ready to begin!"
                  : "Your scheduled task starts in 10 minutes — get ready to begin!"),
        has
            ? "Hello! Your session for $t is starting in 10 minutes. Wrap up your current thoughts so you can transition smoothly."
            : "Hello! Your scheduled task starts in 10 minutes. Get ready to begin.",
      );
    },
    'day_task_started': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty && !b.contains('starts soon')
            ? b
            : (has
                  ? "Task has started — focus in and make great progress!"
                  : "Your scheduled task has started — focus in and make great progress!"),
        has
            ? "It's time. Your focused session for $t begins now. Let's bring full energy and get it done."
            : "It's time. Your focused task session begins now.",
      );
    },
    'day_task_feedback_window': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Halfway check — log a quick progress note to stay on track.",
        has
            ? "Time for a quick progress check on $t. Log your feedback to stay on track."
            : "Time for a quick progress check. Log your feedback to stay on track.",
      );
    },
    'day_task_verification_failed': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "Verification issue on '$t' — review details to resolve it."
                  : "Task verification issue — review details to resolve it."),
        has
            ? "I had a slight issue verifying your task $t. Whenever you have a moment, please check the details."
            : "I had a slight issue verifying your task. Please check the details.",
      );
    },
    'day_task_overdue': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Past its scheduled time. Jump back in whenever you're ready!",
        has
            ? "$t has slipped past its scheduled end time. Whenever you are ready to resume, I'm right here with you."
            : "Your task has slipped past its scheduled end time. Whenever you are ready to resume, I'm right here with you.",
      );
    },
    'day_task_status': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Session concluded. Check your completion status and stats.",
        has
            ? "Your dedicated time for $t has wrapped up. Great effort today!"
            : "Your dedicated task session has wrapped up. Great effort today!",
      );
    },

    // ── Diary ────────────────────────────────────────────────────
    'diary_evening_reminder': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty && !b.toLowerCase().contains('evening reminder')
          ? b
          : "Take a few quiet minutes to capture your reflections in today's diary.",
      "Good evening. As your day winds down, take a few quiet moments to reflect and write in your diary.",
    ),
    'diary_streak_milestone': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty && !b.contains('reached a new streak')
          ? b
          : "Streak milestone reached! Your journaling consistency is inspiring.",
      "Impressive dedication! You've reached a new streak milestone for your diary. Consistency like yours builds great habits.",
    ),
    'diary_locked_soon': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty && !b.toLowerCase().contains('locked soon')
          ? b
          : "Today's diary entry locks at midnight! Record your thoughts before time runs out.",
      "A quick reminder: today's diary entry will lock at midnight. Take a moment to record your thoughts before time runs out.",
    ),

    // ── Long Goals ───────────────────────────────────────────────
    'long_goal_deadline': (t, b, e, a) {
      final has = _hasEntity(t);
      final daysLeft = e['days_left'];
      final prefix = daysLeft != null ? '$daysLeft days left — ' : '';
      return NotificationMessageStrings(
        b.isNotEmpty && !b.contains('starts soon') && !b.startsWith('Goal "')
            ? b
            : (has
                  ? "${prefix}Target deadline closing in — push through the final steps!"
                  : "${prefix}Your long goal deadline is closing in — push through the final steps!"),
        has
            ? "The target date for $t is approaching. Stay steady and focused—you are closer than you think."
            : "Your long goal target date is approaching. Stay steady and focused—you are closer than you think.",
      );
    },
    'long_goal_milestone': (t, b, e, a) {
      final has = _hasEntity(t);
      final pct = e['percentage'];
      final pctText = pct != null
          ? '$pct% milestone unlocked'
          : 'Major milestone unlocked';
      return NotificationMessageStrings(
        b.isNotEmpty ? b : "$pctText! You're moving closer to the finish line.",
        has
            ? "Thrilling news! You've unlocked a major milestone on $t. Celebrate this victory and keep going."
            : "Thrilling news! You've unlocked a major milestone on your long goal. Celebrate this victory and keep going.",
      );
    },
    'long_goal_reminder': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty && !b.contains('starts soon') && !_hasSelfQuotedHeader(b)
            ? b
            : "Session starts soon — set up your workspace and goals.",
        has
            ? "Your dedicated session for $t is just around the corner. Center your focus and get ready to dive in."
            : "Your dedicated goal session is just around the corner. Center your focus and get ready to dive in.",
      );
    },
    'long_goal_started': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty && !b.contains('starts soon')
            ? b
            : "Session started. Time for deep, distraction-free work!",
        has
            ? "Your session for $t is now active. I believe in what you can achieve today. Let's begin."
            : "Your goal session is now active. Let's begin.",
      );
    },
    'long_goal_feedback': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "How is your session going? Log a quick progress update to stay aligned.",
        has
            ? "Checking in on $t. Taking a quick moment to log your progress helps maintain strong momentum."
            : "Checking in on your goal progress. Take a moment to record your momentum.",
      );
    },
    'long_goal_overdue': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Missed a scheduled slot — reset your plan today to keep momentum alive.",
        has
            ? "It looks like $t missed a session. That's okay—let's gracefully reset and get back on track today."
            : "It looks like your goal missed a session. Let's reset and get back on track today.",
      );
    },
    'long_goal_status': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty ? b : "Session ended. Great focus and dedication today!",
        has
            ? "Your deep work session for $t is complete. Take a well-deserved break to recharge your mind."
            : "Your deep work session is complete. Take a well-deserved break to recharge your mind.",
      );
    },
    'long_goal_week_complete': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Weekly goal target accomplished! Outstanding consistency all week.",
        has
            ? "A flawless finish to the week for $t! Building long-term mastery requires this exact dedication. Super proud of you."
            : "A flawless finish to your goal week! Building mastery requires this exact dedication.",
      );
    },

    // ── Weekly Tasks ─────────────────────────────────────────────
    'weekly_task_reminder': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty &&
                !b.contains('Almost time!') &&
                !b.contains('starts soon') &&
                !_hasSelfQuotedHeader(b)
            ? b
            : "Commitment starts soon — get ready for your weekly focus time.",
        has
            ? "Your weekly slot for $t is coming up. I'll be right here to support you when you begin."
            : "Your weekly task slot is coming up. Get ready to begin.",
      );
    },
    'weekly_task_started': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty && !b.contains('starts soon')
            ? b
            : "Now underway! Stay focused and make every minute count.",
        has
            ? "$t is officially underway. Find your flow, stay focused, and let's get to work."
            : "Your weekly task is officially underway. Let's get to work.",
      );
    },
    'weekly_task_feedback': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Checking in — record a quick note on how you're progressing.",
        has
            ? "How is $t going? Take a brief moment to record your progress while it's fresh."
            : "How is your weekly task going? Take a moment to record your progress.",
      );
    },
    'weekly_task_deadline': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty && !b.contains('starts soon')
            ? b
            : "Deadline closing in — ensure your weekly checklist is complete!",
        has
            ? "The window to complete $t is narrowing. Let's find some time soon to finish your weekly checklist."
            : "The window to complete your weekly task is narrowing. Finish strong!",
      );
    },
    'weekly_task_status': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Session concluded. Check your weekly progress breakdown.",
        has
            ? "Your session for $t has ended. Here's a quick summary of what you've accomplished."
            : "Your weekly task session has ended. Check your progress breakdown.",
      );
    },
    'weekly_task_week_complete': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "All weekly targets completed! You crushed your weekly plan.",
        has
            ? "You showed up for $t all week long. That steady effort is what creates massive long-term results."
            : "You showed up all week long! That steady effort creates massive results.",
      );
    },

    // ── Chat ─────────────────────────────────────────────────────
    'chat_new_message': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty ? b : "$actor sent you a message — tap to open the chat.",
        "You have a new message waiting from $actor.",
      );
    },
    'chat_message_reply': (t, b, e, a) {
      final actor = _extractActor(t, e);
      final rawSnippet =
          (e['message'] ?? (b.isNotEmpty ? b : 'to your message'))
              .toString()
              .trim();
      final snippet = rawSnippet.isNotEmpty ? rawSnippet : 'to your message';
      return NotificationMessageStrings(
        b.isNotEmpty ? b : "$actor replied: \"$snippet\"",
        "$actor replied to your message.",
      );
    },
    'chat_message_reaction': (t, b, e, a) {
      final actor = _extractActor(t, e);
      final reaction = (e['reaction'] ?? '❤️').toString();
      return NotificationMessageStrings(
        b.isNotEmpty ? b : "$actor reacted $reaction to your message.",
        "$actor reacted to your message.",
      );
    },
    'chat_mention': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor mentioned you in a chat — tap to see what was said.",
        "$actor has mentioned you in a conversation. Whenever you have a moment, it might require your attention.",
      );
    },
    'chat_invite_received': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty ? b : "You received an invite to join '$t' — tap to accept.",
      "An invitation has arrived. You have been asked to join $t.",
    ),
    'chat_member_promoted': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "You are now an admin of '$t' — manage members and settings.",
      "You have been granted admin privileges for $t.",
    ),

    // ── Social ───────────────────────────────────────────────────
    'social_new_reaction': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor reacted to your post! See the response on your feed.",
        "$actor just interacted with your recent post.",
      );
    },
    'social_new_comment': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor commented on your post — tap to view and reply.",
        "$actor has left a thoughtful comment on your post for you to review.",
      );
    },
    'social_new_reply': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor replied to your comment — tap to continue the conversation.",
        "$actor has replied to your comment, keeping the conversation beautifully alive.",
      );
    },
    'social_post_mention': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor tagged you in a post — check it out on your feed.",
        "$actor just brought you into the conversation. Take a look when you are ready.",
      );
    },
    'social_post_repost': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty ? b : "$actor reposted your post to their feed!",
        "$actor found your post inspiring and reposted it to their feed.",
      );
    },
    'social_post_milestone': (t, b, e, a) {
      final count = e['count'] ?? e['reactions_count'];
      final defaultDisplay = count != null
          ? "Your post just reached $count reactions! 🔥"
          : "Your post reached a new milestone on Nova! 🔥";
      final defaultSpoken = count != null
          ? "Your recent post has now surpassed $count reactions. Great consistency!"
          : "Your recent post reached an exciting milestone on Nova. Great consistency!";
      return NotificationMessageStrings(
        b.isNotEmpty ? b : defaultDisplay,
        defaultSpoken,
      );
    },
    'social_new_follower': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor started following your journey! Tap to view their profile.",
        "Your ideas are resonating. $actor has just started following your journey.",
      );
    },
    'social_new_unfollower': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor is no longer following. Stay focused on your personal growth!",
        "$actor has quietly unfollowed. Focus on the ones who stay and grow with you.",
      );
    },
    'social_follower_new_post': (t, b, e, a) {
      final actor = _extractActor(t, e);
      final rawSnippet =
          (e['message'] ?? (b.isNotEmpty ? b : 'Check out their update'))
              .toString()
              .trim();
      final snippet = rawSnippet.isNotEmpty
          ? rawSnippet
          : 'Check out their update';
      return NotificationMessageStrings(
        b.isNotEmpty ? b : "$actor shared a new post: \"$snippet\"",
        "$actor just shared a new update. Take a look on your feed.",
      );
    },
    'social_follow_suggestion': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "Discover inspiring peers on Nova with similar productivity goals! ✨",
      "We've discovered peers on Nova with inspiring journeys. Tap to view your suggestions.",
    ),
    'mention': (t, b, e, a) =>
        NotificationTtsMessages._messages['social_post_mention']!(t, b, e, a),

    // ── Stories ───────────────────────────────────────────────────
    'story_new_from_following': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor shared a new story. View it before it disappears!",
        "$actor has posted a new 24-hour story. Catch up with their day.",
      );
    },
    'story_reaction': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty ? b : "$actor reacted to your story! ❤️",
        "$actor reacted to your story.",
      );
    },
    'story_view_milestone': (t, b, e, a) {
      final count = e['count'] ?? e['views_count'];
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (count != null
                  ? "Your story reached $count views! 🔥"
                  : "Your story reached a new view milestone! 🔥"),
        count != null
            ? "Your story has been viewed by $count people. Excellent reach!"
            : "Your story reached an exciting view milestone on Nova.",
      );
    },

    // ── System ───────────────────────────────────────────────────
    'system_update': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "A new version of Time Chart is available with fresh features and improvements!",
      "I have an exciting update ready for the app. It will refine your experience whenever you are ready to install it.",
    ),
    'system_alert': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : (e['message'] as String?) ??
                "Important account notice — tap to review security & system details.",
      "This is important. There is an account notice regarding your profile. Please review this to ensure your security.",
    ),
    'announcement': (t, b, e, a) {
      final title =
          t.isNotEmpty && t != 'this item' && t.toLowerCase() != 'announcement'
          ? t
          : 'Stay tuned for new updates!';
      return NotificationMessageStrings(
        b.isNotEmpty ? b : "New Announcement: $title",
        "I have a brief announcement to share with you: $title.",
      );
    },
    'maintenance': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "Scheduled server maintenance is coming up. Save your offline work in advance.",
      "Please note that scheduled maintenance is approaching. The app will take a brief rest to improve its systems.",
    ),

    // ── Dashboard & Analytics ────────────────────────────────────
    'dashboard_new_reward': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "New reward earned: '$t'! Visit your rewards showcase to view it."
                  : "New achievement reward earned! Visit your rewards showcase to claim it."),
        has
            ? "Congratulations! You have earned a beautiful new reward—$t. I hope this brings a smile to your face."
            : "Congratulations! You have earned a new achievement reward.",
      );
    },
    'dashboard_streak_lost': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "Your previous streak ended. Today is day 1 of an even stronger new streak!",
      "It appears our streak has gently come to a close. No matter—every day is a fresh canvas. Let's start a beautiful new streak today.",
    ),
    'dashboard_no_activity': (t, b, e, a) {
      final slot = (e['time_of_day'] ?? e['slot'] ?? '')
          .toString()
          .toLowerCase();
      String defaultDisplay;
      String defaultSpoken;
      if (slot == '12pm' || slot == 'midday' || slot == 'noon') {
        defaultDisplay =
            "Midday check-in: No tasks scheduled today. Take a moment to plan your afternoon!";
        defaultSpoken =
            "It's midday and your schedule is open. There's still plenty of time to set and accomplish a goal today.";
      } else if (slot == '3pm' || slot == 'afternoon') {
        defaultDisplay =
            "Afternoon check-in: Still nothing planned today. Add a task to make afternoon progress!";
        defaultSpoken =
            "Good afternoon. You still have no tasks scheduled for today. There is plenty of time left to conquer a goal—let's plan a task together!";
      } else if (slot == '5pm' || slot == 'evening') {
        defaultDisplay =
            "Evening check-in: No tasks logged today. Plan ahead for tomorrow or wrap up today's goals!";
        defaultSpoken =
            "Good evening. You didn't schedule any tasks today. Take a quick moment to review your day or plan ahead for tomorrow.";
      } else {
        // 7am / morning / default
        defaultDisplay =
            "Nothing scheduled today. Add some tasks to make the most of your day.";
        defaultSpoken =
            "Good morning. You have nothing scheduled for today yet. Consider adding some tasks to plan your day and stay on track.";
      }
      return NotificationMessageStrings(
        b.isNotEmpty ? b : defaultDisplay,
        defaultSpoken,
      );
    },
    'dashboard_streak_warning': (t, b, e, a) {
      final isFree = e['is_free_tier'] == true;
      final fallbackDisplay = isFree
          ? "Your streak is at risk! Complete a scheduled task before midnight to protect your streak."
          : "Your streak is at risk! Complete a task or log your diary before midnight to keep it alive.";
      final fallbackSpoken = isFree
          ? "Your streak is at risk tonight. Completing a scheduled task before midnight will protect your streak!"
          : "Your streak is at risk tonight. A quick task completion or diary entry before midnight will protect your streak!";
      return NotificationMessageStrings(
        b.isNotEmpty ? b : fallbackDisplay,
        fallbackSpoken,
      );
    },
    'dashboard_streak_status': (t, b, e, a) {
      final days = int.tryParse((e['streak_days'] ?? '').toString());
      final defaultDisplay = (days != null && days >= 2)
          ? "You're on a $days-day consistency streak! Keep building unstoppable momentum."
          : "You are building strong consistency. Keep the momentum alive!";
      final defaultSpoken = (days != null && days >= 2)
          ? "Amazing work! You are on a $days-day streak. Keep building day by day."
          : "Here is a look at your current streak. You are building something remarkable, day by day.";
      return NotificationMessageStrings(
        b.isNotEmpty ? b : defaultDisplay,
        defaultSpoken,
      );
    },
    'dashboard_monthly_report': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "Your monthly performance report is ready! Discover your productivity insights.",
      "Your monthly performance report is ready. Let's take a look at everything you achieved over the last month.",
    ),

    // ── Competition ──────────────────────────────────────────────
    'competition_new_follower': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor added you to their competition circle — see their challenges.",
        "$actor has brought you into their competition circle.",
      );
    },
    'competition_new_unfollower': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor is no longer tracking you in their competition circle.",
        "$actor is no longer tracking you in their competition circle.",
      );
    },
    'competition_added_as_member': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "You've been added to the battle '$t'! View rules and challengers now.",
      "Excellent! You have been warmly welcomed into the competition $t. Show them what you are capable of.",
    ),
    'competition_no_opponents': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "'$t' currently has no opponents. Invite friends to start the challenge!",
      "$t is currently quite peaceful without opponents. Consider inviting a friend to spark some healthy rivalry.",
    ),
    'competition_empty_slots': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "'$t' has open slots! Invite friends or challengers to fill the battle before it starts.",
      "There is still room in $t. Bringing in more challengers will make this battle truly engaging.",
    ),
    'competition_going_to_lose': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "Your rank is slipping in '$t'! Complete scheduled tasks now to reclaim your lead.",
      "I see your position softening in $t. Complete your tasks now to push back and reclaim your standing.",
    ),
    'competition_lost': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "'$t' battle concluded. Great effort — check the final leaderboard and prepare for the rematch!",
      "$t has drawn to a close. While it wasn't your victory this time, the resilience you built is entirely yours to keep.",
    ),
    'competition_won': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "Victory in '$t'! You claimed 1st place and earned your reward. Tap to see the leaderboard.",
      "A magnificent victory! You have officially won $t and claimed first place. Revel in this moment—you have absolutely earned it.",
    ),
    'leaderboard_top_100': (t, b, e, a) {
      final rank = e['rank'] ?? e['global_rank'];
      final rankStr = rank != null ? '#$rank' : '';
      final defaultDisplay = rankStr.isNotEmpty
          ? "You're ranked $rankStr on the global leaderboard! Check the Top 100 standings."
          : "You've ascended into the Top 100 on the global leaderboard!";
      final defaultSpoken = rankStr.isNotEmpty
          ? "Outstanding news! You are now ranked number $rank on the global leaderboard. Keep up the amazing work!"
          : "Outstanding news! You have ascended into the top 100 on the leaderboard. Your quiet dedication is speaking volumes.";
      return NotificationMessageStrings(
        b.isNotEmpty ? b : defaultDisplay,
        defaultSpoken,
      );
    },
    'leaderboard_top100': (t, b, e, a) =>
        NotificationTtsMessages._messages['leaderboard_top_100']!(t, b, e, a),

    // ── Mentorship ───────────────────────────────────────────────
    'mentorship_request': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "New mentorship request from $actor — review their learning goals.",
        "Someone is looking to learn from you. You have a new mentorship request from $actor.",
      );
    },
    'mentorship_response': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Update on your mentorship with $actor — tap to view details.",
        "A gentle update regarding your mentorship journey with $actor.",
      );
    },
    'mentorship_encouragement': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$actor sent you a note of encouragement to fuel your journey!",
        "$actor has sent a heartfelt note of encouragement your way. Let their belief in you fuel your next step.",
      );
    },
    'mentee_milestone': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Mentee milestone: $actor just hit a major goal! Tap to congratulate them.",
        "A proud moment: your mentee, $actor, has just achieved a milestone. Your guidance is making a profound difference.",
      );
    },
    'expiry_warning': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Mentorship with $actor expires in 24 hours. Schedule your final check-in.",
        "A quiet reminder that your mentorship window with $actor will gently close in 24 hours.",
      );
    },
    'expired': (t, b, e, a) {
      final actor = _extractActor(t, e);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Mentorship cycle with $actor has concluded. Review final takeaways and notes.",
        "Your active mentorship period with $actor has concluded. The wisdom shared, however, will endure.",
      );
    },

    // ── Subscription & Monetization (Meaningful Full Names) ──────────
    // A. Sachet Micro-Pass Offers
    'subscription_first_time_crunch_pass_offer': (t, b, e, a) {
      final price = (e['price'] ?? '₹9').toString();
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Big weekend goals? Unlock 24 hours of Pro with your exclusive first-time $price Crunch Pass — 1-tap UPI, no auto-debit!",
        "Big goals for this weekend? Unlock 24 hours of Pro access with your exclusive first-time 9-rupee Crunch Pass. Instant UPI with no recurring auto-debit.",
      );
    },
    'subscription_first_time_sprint_pass_offer': (t, b, e, a) {
      final price = (e['price'] ?? '₹19').toString();
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Ready for a breakthrough? Unlock 7 full days of Pro with your first-time $price Sprint Pass — unlimited tasks, Diary & Nova AI!",
        "Ready for a breakthrough? Unlock 7 full days of Pro access with your first-time 19-rupee Sprint Pass. Unlimited tasks, personal diary, and Nova AI.",
      );
    },
    'subscription_weekend_pass_offer': (t, b, e, a) {
      final price = (e['price'] ?? '₹9').toString();
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Fuel your weekend momentum! Get 24 hours of full Pro access with the $price Weekend Crunch Pass — 1-tap UPI, no auto-debit!",
        "Power up your weekend. Unlock 24 hours of Pro access with the 9-rupee Weekend Crunch Pass. Instant UPI with no recurring auto-debit.",
      );
    },
    'subscription_pro_upgrade_offer': (t, b, e, a) {
      final price = (e['price'] ?? '₹49/mo').toString();
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Take your productivity to the next level. Upgrade to Time Chart Pro for unlimited tasks, Personal Diary, and full analytics for just $price.",
        "Take your productivity to the next level. Upgrade to Time Chart Pro for unlimited tasks, personal diary, and full analytics for just 49 rupees a month.",
      );
    },

    // B. Feature & Limit Thresholds
    'subscription_day_task_limit_approach': (t, b, e, a) {
      final used = e['used_count'] ?? 8;
      final total = e['total_limit'] ?? 10;
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "You've used $used of your $total weekly day tasks. Upgrade to Pro for unlimited tasks and deep focus.",
        "You have used $used of your $total weekly day tasks. Upgrading to Pro gives you unlimited daily tasks and deep focus whenever you need.",
      );
    },
    'subscription_day_task_limit_reached': (t, b, e, a) {
      final used = e['used_count'] ?? 10;
      final total = e['total_limit'] ?? 10;
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Weekly free day task limit reached ($used/$total tasks)! Upgrade to Pro for unlimited daily tasks, Personal Diary, and Nova AI starting at ₹49/mo.",
        "You have reached your weekly free day task limit of $total tasks. Upgrade to Pro for unlimited daily tasks, your personal diary, and Nova AI starting at 49 rupees a month.",
      );
    },
    'subscription_weekly_task_limit_reached': (t, b, e, a) {
      final used = e['used_count'] ?? 1;
      final total = e['total_limit'] ?? 1;
      final suggested = (e['suggested_plan'] ?? 'pro').toString();
      final planName = suggested == 'ultimate'
          ? 'Ultimate (₹99/mo)'
          : 'Pro (₹49/mo)';
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Weekly task limit reached ($used/$total active tasks)! Upgrade to $planName for more weekly planning power.",
        "You have reached your weekly task limit of $total active tasks. Upgrade to $planName to schedule and track more recurring weekly habits.",
      );
    },
    'subscription_long_goal_limit_reached': (t, b, e, a) {
      final used = e['used_count'] ?? 1;
      final total = e['total_limit'] ?? 1;
      final suggested = (e['suggested_plan'] ?? 'pro').toString();
      final planName = suggested == 'ultimate'
          ? 'Ultimate (₹99/mo)'
          : 'Pro (₹49/mo)';
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Long-term goal limit reached ($used/$total active goals)! Upgrade to $planName to set and conquer ambitious multi-month milestones.",
        "You have reached your active long goal limit of $total. Upgrade to $planName to plan and conquer multiple ambitious milestones.",
      );
    },
    'subscription_bucket_limit_reached': (t, b, e, a) {
      final used = e['used_count'] ?? 1;
      final total = e['total_limit'] ?? 1;
      final suggested = (e['suggested_plan'] ?? 'pro').toString();
      final planName = suggested == 'ultimate'
          ? 'Ultimate (₹99/mo)'
          : 'Pro (₹49/mo)';
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Bucket list limit reached ($used/$total active buckets)! Upgrade to $planName for unlimited dream categories.",
        "You have reached your active bucket list limit of $total. Upgrade to $planName to add more life dreams and aspirational goals.",
      );
    },
    'subscription_diary_limit_approach': (t, b, e, a) {
      final used = e['used_count'] ?? 12;
      final total = e['total_limit'] ?? 15;
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "You've written $used of your $total monthly diary entries. Upgrade to Pro for unlimited journaling, audio reflections, and Nova AI.",
        "You have written $used of your $total monthly diary entries. Upgrading to Pro gives you unlimited personal journaling and voice reflections.",
      );
    },
    'subscription_diary_limit_reached': (t, b, e, a) {
      final used = e['used_count'] ?? 15;
      final total = e['total_limit'] ?? 15;
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Monthly free diary limit reached ($used/$total entries). Upgrade to Pro for unlimited entries, audio memos, and Nova AI reflections.",
        "You have reached your monthly diary limit of $total entries. Upgrade to Pro for unlimited journaling, voice memos, and Nova AI reflections.",
      );
    },
    'subscription_community_limit_reached': (t, b, e, a) {
      final suggested = (e['suggested_plan'] ?? 'pro').toString();
      final planName = suggested == 'creator_vip'
          ? 'Creator VIP (₹199/mo)'
          : suggested == 'ultimate'
          ? 'Ultimate (₹99/mo)'
          : 'Pro (₹49/mo)';
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Community creation requires $planName. Upgrade now to launch your public habit community and inspire members!",
        "Creating a community requires an upgraded plan. Upgrade to $planName to build your community and inspire others.",
      );
    },
    'subscription_group_limit_reached': (t, b, e, a) {
      final count = e['created_groups'] ?? e['limit'] ?? 2;
      final limit = e['limit'] ?? 2;
      final suggested = (e['suggested_plan'] ?? 'pro').toString();
      final planName = suggested == 'creator_vip'
          ? 'Creator VIP (₹199/mo)'
          : suggested == 'ultimate'
          ? 'Ultimate (₹99/mo)'
          : 'Pro (₹49/mo)';
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Group limit reached ($count/$limit groups). Upgrade to $planName to create and lead more groups!",
        "You have reached your group creation limit of $limit. Upgrade to $planName to create and lead more study batches and collaborative groups.",
      );
    },
    'subscription_competition_limit_reached': (t, b, e, a) {
      final active = e['active_count'] ?? 1;
      final limit = e['limit'] ?? 1;
      final suggested = (e['suggested_plan'] ?? 'pro').toString();
      final planName = suggested == 'ultimate'
          ? 'Ultimate (₹99/mo)'
          : 'Pro (₹49/mo)';
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Active competition limit reached ($active/$limit)! Upgrade to $planName for more challenges and tournaments.",
        "You have reached your active competition limit of $limit. Upgrade to $planName to participate in more challenges, duels, and tournaments.",
      );
    },
    'subscription_mentorship_limit_reached': (t, b, e, a) {
      final count = e['connection_count'] ?? 2;
      final limit = e['limit'] ?? 2;
      final suggested = (e['suggested_plan'] ?? 'pro').toString();
      final planName = suggested == 'creator_vip'
          ? 'Creator VIP (₹199/mo)'
          : suggested == 'ultimate'
          ? 'Ultimate (₹99/mo)'
          : 'Pro (₹49/mo)';
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Mentorship limit reached ($count/$limit connections). Upgrade to $planName to connect with more mentors and mentees.",
        "You have reached your mentorship connection limit of $limit. Upgrade to $planName to expand your network and connect with more mentors and mentees.",
      );
    },
    'subscription_social_post_limit_reached': (t, b, e, a) {
      final used = e['used_count'] ?? 2;
      final total = e['total_limit'] ?? 2;
      final suggested = (e['suggested_plan'] ?? 'pro').toString();
      final planName = suggested == 'ultimate'
          ? 'Ultimate (₹99/mo)'
          : 'Pro (₹49/mo)';
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Daily post limit reached ($used/$total posts today)! Upgrade to $planName to share unlimited updates and insights with your community.",
        "You have reached your daily post limit of $total posts. Upgrade to $planName to share unlimited updates with your community.",
      );
    },

    // C. Gamified Unlocks & Nudges
    'subscription_streak_reward_unlocked': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "🎉 Consistency Champion! You've completed 7 days with AI verification. 15 Days of Pro Access have been unlocked for ₹0!",
      "Congratulations! You completed a seven-day verified streak. Fifteen days of full Pro access have been unlocked for you completely free.",
    ),
    'subscription_referral_reward_unlocked': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "🎁 Referral Milestone Achieved! 3 friends joined Time Chart. Enjoy 30 Days of Free Pro Access on us!",
      "Fantastic news! Three friends have joined through your invite. You have unlocked thirty full days of free Pro access.",
    ),
    'subscription_streak_nudge': (t, b, e, a) {
      final days = e['streak_days'] ?? 3;
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "$days-day streak achieved! Reflect on your growth with Personal Diary on Time Chart Pro.",
        "Incredible! A $days-day streak achieved. You can now unlock your personal diary to reflect on your journey with Time Chart Pro.",
      );
    },

    // D. Subscription Lifecycle
    'subscription_activated': (t, b, e, a) {
      final rawTier = (e['tier'] ?? 'pro').toString();
      final tierName = rawTier == 'creator_vip'
          ? 'Creator & Mentor VIP'
          : rawTier == 'ultimate'
          ? 'Ultimate Elite'
          : 'Pro Achiever';
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Welcome to Time Chart $tierName! You've unlocked Personal Diary, Unlimited Tasks, and Nova AI.",
        "Welcome to Time Chart $tierName! You have unlocked your personal diary, unlimited tasks, and full Nova AI features. Let's make every moment count.",
      );
    },
    'subscription_expiry_warning': (t, b, e, a) {
      final tier = (e['tier'] ?? 'Pro').toString();
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Your $tier access expires in 3 days. Renew to keep your Personal Diary and unlimited tasks active.",
        "A gentle reminder that your $tier access will expire in 3 days. Renew now to keep your personal diary and unlimited tasks active.",
      );
    },
    'subscription_pass_expiring_soon': (t, b, e, a) {
      final passName = (e['pass_name'] ?? 'Pro Pass').toString();
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Your $passName expires in 2 hours! Wrap up your tasks or extend your pass to keep full access uninterrupted.",
        "Heads up! Your $passName will expire in two hours. Complete your priority tasks or extend your pass to stay in flow.",
      );
    },
    'subscription_expired': (t, b, e, a) {
      final tier = (e['tier'] ?? 'Pro').toString();
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Your $tier access has concluded. Your diary and goal history are safely stored for whenever you return.",
        "Your $tier access has gently concluded. All your diary entries and goal history are securely preserved whenever you choose to return.",
      );
    },
    'subscription_payment_failed': (t, b, e, a) => NotificationMessageStrings(
      b.isNotEmpty
          ? b
          : "Payment failed for your subscription renewal. Update your payment method to prevent losing Pro perks.",
      "A quick notice: your subscription renewal payment was unsuccessful. Please update your payment method to ensure uninterrupted Pro access.",
    ),

    // E. Advertisement & Sponsored Boosts
    'subscription_post_boost_activated': (t, b, e, a) {
      final pkgName = (e['package_name'] ?? 'Boost').toString();
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Your $pkgName is now active! Your post is being spotlighted across the community and discover feeds.",
        "Great news! Your $pkgName is live. Your post is now being actively highlighted across the community and discover feeds.",
      );
    },
    'subscription_post_boost_expired': (t, b, e, a) {
      final views = e['impressions'] ?? e['views'] ?? 0;
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : "Your post boost campaign has concluded with $views impressions! Check your analytics dashboard for detailed engagement.",
        "Your boost campaign has completed with $views impressions. Check your analytics to see how your audience engaged.",
      );
    },

    // Legacy Aliases
    'subscription_first_time_crunch': (t, b, e, a) =>
        _messages['subscription_first_time_crunch_pass_offer']!(t, b, e, a),
    'subscription_first_time_sprint': (t, b, e, a) =>
        _messages['subscription_first_time_sprint_pass_offer']!(t, b, e, a),
    'subscription_weekend_pass': (t, b, e, a) =>
        _messages['subscription_weekend_pass_offer']!(t, b, e, a),
    'subscription_pro_upgrade': (t, b, e, a) =>
        _messages['subscription_pro_upgrade_offer']!(t, b, e, a),
    'subscription_limit_approach': (t, b, e, a) =>
        _messages['subscription_day_task_limit_approach']!(t, b, e, a),
    'subscription_limit_reached': (t, b, e, a) =>
        _messages['subscription_day_task_limit_reached']!(t, b, e, a),
    'subscription_expiry_warn': (t, b, e, a) =>
        _messages['subscription_expiry_warning']!(t, b, e, a),

    'pomodoro': (t, b, e, a) {
      final mode = (e['mode'] ?? '').toString();
      final taskTitle = (e['taskTitle'] ?? '').toString().trim();
      final isBreak = mode == 'shortBreak' || mode == 'longBreak';
      if (isBreak) {
        return NotificationMessageStrings(
          b.isNotEmpty
              ? b
              : 'Your break is over — ready for your next focus sprint!',
          'Hello, this is $a. Your break has ended${taskTitle.isNotEmpty ? ' for $taskTitle' : ''}. Ready to get back into focus mode!',
        );
      }
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (taskTitle.isNotEmpty
                  ? "Focus sprint finished for '$taskTitle'! Take a breather."
                  : 'Focus sprint complete! Time for a restorative break.'),
        b.isNotEmpty
            ? b
            : 'Great work! Your focus sprint${taskTitle.isNotEmpty ? ' on $taskTitle' : ''} is complete. Take a moment to breathe and recharge.',
      );
    },

    'default_type': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "You have a new update regarding '$t'."
                  : "You have a new notification."),
        b.isNotEmpty
            ? (has ? "$t. $b" : b)
            : (has
                  ? "Hello, this is $a. You have an update regarding $t."
                  : "Hello, this is $a. You have a new update."),
      );
    },
    'default': (t, b, e, a) {
      final has = _hasEntity(t);
      return NotificationMessageStrings(
        b.isNotEmpty
            ? b
            : (has
                  ? "You have a new update regarding '$t'."
                  : "You have a new notification."),
        b.isNotEmpty
            ? (has ? "$t. $b" : b)
            : (has
                  ? "Hello, this is $a. You have an update regarding $t."
                  : "Hello, this is $a. You have a new update."),
      );
    },
  };
}
