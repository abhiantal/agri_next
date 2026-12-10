// ==============================================================================
// FILE: lib/core/constants/app_links.dart
// ARCHITECTURE: Centralized Links, URIs & Routing Registry for Time Chart App
// ==============================================================================
//
// PURPOSE:
// Single source of truth for ALL external links, deep links, web endpoints,
// customer support routes, store URLs, share message templates, and policy documents.
//
// ZERO HARDCODED URLS:
// Every URL, deep link scheme, redirect URL, and share message across the entire
// application (tasks, goals, buckets, diaries, profiles, chats, posts, forgot-password,
// invites) MUST be defined and referenced from this class.
// ==============================================================================

class AppLinks {
  AppLinks._(); // Private constructor to prevent instantiation

  // ============================================================================
  // 1. PRIMARY DOMAINS & BASE HOSTS
  // ============================================================================

  /// Live Supabase Cloud API Base
  static const String supabaseProjectUrl =
      'https://sydhhdgisrqtelvivjbz.supabase.co';

  /// Primary universal link gateway hosted on Supabase Edge Functions.
  /// Automatically redirects incoming clicks to timechart:// scheme and renders
  /// rich OpenGraph link preview cards when shared on WhatsApp, Telegram, etc.
  static const String webBaseUrl = '$supabaseProjectUrl/functions/v1/timechart';

  /// Official website for Time Chart.
  static const String officialWebsiteUrl =
      'https://abhiantal.github.io/timechart-web/';

  /// Direct routing for new users to install the app and bind referral codes via the official website.
  static const String appDownloadBaseUrl = officialWebsiteUrl;

  /// Custom URL scheme registered in AndroidManifest.xml and iOS Info.plist.
  /// Direct mobile app deep linking (`timechart://...`).
  static const String appScheme = 'timechart';

  /// Android package-qualified custom scheme for OAuth and cold/warm link handling.
  static const String appPackageScheme = 'com.timechart.app';

  // ============================================================================
  // 2. AUTHENTICATION & REDIRECT URLS
  // ============================================================================

  /// [USED IN]: `AuthProvider.resetPassword`
  /// [WHY]: Custom scheme callback passed to Supabase auth for password recovery.
  /// When user taps the email reset link on mobile, Supabase redirects here to open the app.
  static const String authPasswordResetRedirectUrl =
      '$appScheme://reset-password';

  /// [USED IN]: Web browser fallback for password reset.
  static const String authPasswordResetWebRedirectUrl =
      '$webBaseUrl/reset-password';

  /// [USED IN]: `AuthProvider.signUp` email verification confirmation.
  static const String authEmailConfirmationRedirectUrl =
      '$appScheme://login-callback';

  /// [USED IN]: OAuth sign-in providers (Google, Apple, etc.).
  static const String authOAuthRedirectUrl =
      '$appPackageScheme://login-callback';

  // ============================================================================
  // 3. DEEP LINK URL BUILDERS (WEB & APP SCHEME)
  // ============================================================================

  /// Universal Web URL for a Post
  static String postUrl(String postId) => '$webBaseUrl/post/$postId';

  /// Custom scheme Deep Link for a Post
  static String postDeepLink(String postId) => '$appScheme://post/$postId';

  /// Universal Web URL for a Story
  static String storyUrl(String storyId) => '$webBaseUrl/story/$storyId';

  /// Custom scheme Deep Link for a Story
  static String storyDeepLink(String storyId) => '$appScheme://story/$storyId';

  /// Universal Web URL for a User Profile
  static String profileUrl(String userId) => '$webBaseUrl/profile/$userId';

  /// Custom scheme Deep Link for a User Profile
  static String profileDeepLink(String userId) =>
      '$appScheme://profile/$userId';

  /// Universal Web URL for Chat / Community Invite
  static String chatInviteUrl(String chatId) => '$webBaseUrl/join?c=$chatId';

  /// Custom scheme Deep Link for Chat / Community Invite
  static String chatDeepLink(String chatId) => '$appScheme://join/$chatId';

  /// Universal Web URL for a Task (Day or Weekly task)
  static String taskUrl(String taskId) => '$webBaseUrl/task/$taskId';

  /// Custom scheme Deep Link for a Task
  static String taskDeepLink(String taskId) => '$appScheme://task/$taskId';

  /// Universal Web URL for a Long-Term Goal
  static String goalUrl(String goalId) => '$webBaseUrl/goal/$goalId';

  /// Custom scheme Deep Link for a Long-Term Goal
  static String goalDeepLink(String goalId) => '$appScheme://goal/$goalId';

  /// Universal Web URL for a Bucket List Item
  static String bucketUrl(String bucketId) => '$webBaseUrl/bucket/$bucketId';

  /// Custom scheme Deep Link for a Bucket List Item
  static String bucketDeepLink(String bucketId) =>
      '$appScheme://bucket/$bucketId';

  /// Universal Web URL for a Diary Reflection Entry
  static String diaryUrl(String diaryId) => '$webBaseUrl/diary/$diaryId';

  /// Custom scheme Deep Link for a Diary Reflection Entry
  static String diaryDeepLink(String diaryId) => '$appScheme://diary/$diaryId';

  /// Universal Web URL for Squad Join
  static String squadInviteUrl(String squadCode) =>
      '$webBaseUrl/squad?code=$squadCode';

  /// Custom scheme Deep Link for Squad Join
  static String squadDeepLink(String squadCode) =>
      '$appScheme://squad/$squadCode';

  /// Gamified referral reward install link
  static String referralInviteUrl(String referralCode) =>
      '$appDownloadBaseUrl?ref=$referralCode';

  /// Cryptographic QR verification link on luxury achievement PDF certificates
  static String certificateVerifyUrl(String userId) =>
      '$webBaseUrl/verify/$userId';

  /// Canonical universal URL for any shared personal milestone item
  static String sharedItemUrl(String? postType, String? itemId) {
    final cleanType = _normalizePostType(postType);
    final cleanId = itemId ?? '';
    return '$webBaseUrl/$cleanType/$cleanId';
  }

  /// Canonical custom scheme deep link for any shared personal milestone item
  static String sharedItemDeepLink(String? postType, String? itemId) {
    final cleanType = _normalizePostType(postType);
    final cleanId = itemId ?? '';
    return '$appScheme://$cleanType/$cleanId';
  }

  // ============================================================================
  // 4. RICH SHARE MESSAGE TEMPLATES
  // ============================================================================

  /// Generates an engaging share message for a Task (Day Task or Weekly Task)
  static String taskShareMessage({
    required String title,
    required String taskId,
    String? category,
  }) {
    final link = taskUrl(taskId);
    final categoryText = category != null && category.isNotEmpty
        ? ' [$category]'
        : '';
    return '🎯 Milestone Task on Time Chart: "$title"$categoryText\n\n'
        'I am executing this task to stay consistent and master my time. Track with me:\n'
        '$link';
  }

  /// Generates an inspiring share message for a Long-Term Goal
  static String goalShareMessage({
    required String title,
    required String goalId,
    int? progress,
  }) {
    final link = goalUrl(goalId);
    final progressText = progress != null ? ' ($progress% Completed)' : '';
    return '🏆 Long-Term Goal on Time Chart: "$title"$progressText\n\n'
        'Follow my progress as I work toward achieving this major milestone:\n'
        '$link';
  }

  /// Generates an exciting share message for a Bucket List Dream
  static String bucketShareMessage({
    required String title,
    required String bucketId,
  }) {
    final link = bucketUrl(bucketId);
    return '✨ Bucket List Dream on Time Chart: "$title"\n\n'
        'Checking off dreams and life milestones one by one. Check it out:\n'
        '$link';
  }

  /// Generates a thoughtful share message for a Diary Reflection Entry
  static String diaryShareMessage({
    required String title,
    required String diaryId,
  }) {
    final link = diaryUrl(diaryId);
    return '📖 Daily Reflection on Time Chart: "$title"\n\n'
        'Documenting lessons, mindful habits, and personal growth:\n'
        '$link';
  }

  /// Universal dispatcher for sharing any personal milestone item
  static String sharedItemMessage({
    required String? postType,
    required String title,
    required String itemId,
    int? progress,
    String? category,
  }) {
    final type = _normalizePostType(postType);
    switch (type) {
      case 'goal':
        return goalShareMessage(
          title: title,
          goalId: itemId,
          progress: progress,
        );
      case 'bucket':
        return bucketShareMessage(title: title, bucketId: itemId);
      case 'diary':
        return diaryShareMessage(title: title, diaryId: itemId);
      case 'task':
      default:
        return taskShareMessage(
          title: title,
          taskId: itemId,
          category: category,
        );
    }
  }

  /// Generates a social feed post share message
  static String postShareMessage({
    required String postId,
    String? caption,
    String? authorName,
  }) {
    final link = postUrl(postId);
    final byText = authorName != null && authorName.isNotEmpty
        ? ' by $authorName'
        : '';
    final captionText = caption != null && caption.trim().isNotEmpty
        ? '"${caption.trim()}"\n\n'
        : '';
    return '💡 Check out this update on Time Chart$byText:\n\n'
        '$captionText'
        '$link';
  }

  /// Generates a public profile share message
  static String profileShareMessage({
    required String username,
    required String userId,
    int? streak,
  }) {
    final link = profileUrl(userId);
    final streakText = streak != null && streak > 0
        ? ' 🔥 $streak Day Streak'
        : '';
    return '🌟 Check out @$username\'s habit profile on Time Chart!$streakText\n\n'
        'Track daily routines, goals, and productivity together:\n'
        '$link';
  }

  /// Generates a group or community chat invite message
  static String chatInviteMessage({
    required String groupName,
    required String chatId,
  }) {
    final link = chatInviteUrl(chatId);
    return '💬 Join "$groupName" on Time Chart!\n\n'
        'Collaborate, share daily updates, and stay accountable with the squad:\n'
        '$link';
  }

  /// Generates a Squad subscription invite message
  static String squadInviteMessage({
    required String squadCode,
    String? squadName,
  }) {
    final directLink = squadInviteUrl(squadCode);
    final name = squadName != null && squadName.isNotEmpty
        ? ' "$squadName"'
        : '';
    return '🔥 Join my Squad$name on Time Chart! We get full Ultimate Elite access together.\n\n'
        '1. Open Time Chart\n'
        '2. Go to Subscription > Join Squad\n'
        '3. Enter Squad Code: $squadCode\n\n'
        'Or tap to join directly:\n$directLink';
  }

  /// Generates an app download & referral reward invite message
  static String referralInviteMessage({
    required String referralCode,
    String? senderName,
  }) {
    final link = referralInviteUrl(referralCode);
    final header = (senderName != null && senderName.trim().isNotEmpty)
        ? '👋 Hey! $senderName here — I use Time Chart to track my goals & build real habits. You should try it!\n\n'
        : '🚀 Master your time, build unstoppable habits, and achieve your goals with Time Chart!\n\n';
    return '$header'
        '📲 Download the app here:\n'
        '$link\n\n'
        '🎁 Use my referral code at sign-up and unlock bonus rewards:\n'
        '   ✨ Code: $referralCode\n\n'
        '🔥 Track streaks · Join challenges · Level up together!\n'
        '#TimeChart #HabitTracking';
  }

  // ============================================================================
  // 5. STORE & DISTRIBUTION LINKS
  // ============================================================================

  /// Google Play Store listing for Time Chart.
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.timechart.app';

  /// Apple App Store product page for iOS devices.
  static const String appStoreUrl =
      'https://apps.apple.com/app/time-chart-habit-os/id000000000';

  // ============================================================================
  // 6. LEGAL, POLICIES & COMPLIANCE LINKS
  // ============================================================================

  /// Publicly accessible Terms and Conditions hosted on GitHub Pages (no custom domain required).
  static const String termsOfServiceUrl = '$officialWebsiteUrl#terms';

  /// Unified Privacy Policy section hosted on the official GitHub Pages Terms & Privacy portal.
  static const String privacyPolicyUrl = '$officialWebsiteUrl#terms';

  /// Billing, Sachet Passes, UPI & refund terms hosted on the website Terms & Billing sections.
  static const String refundPolicyUrl = '$officialWebsiteUrl#terms';

  /// Gamified reward program rules, plans, and Nova AI token limits.
  static const String gamifiedRulesUrl = '$officialWebsiteUrl#billing';

  /// Unified account login, signup, and Google Play account deletion portal.
  static const String deleteAccountUrl = '$officialWebsiteUrl#delete-account';

  // ============================================================================
  // 7. CUSTOMER SUPPORT & CONTACT INFORMATION
  // ============================================================================

  /// Primary support mailbox for billing disputes, bug reports, and account help.
  static const String supportEmail = 'timechart011@gmail.com';

  /// Technical contact address for core engineering and developer inquiries.
  static const String developerEmail = 'akantal011@gmail.com';

  /// Standardized RFC 2368 mailto URI prefilling recipient and subject.
  static Uri supportEmailUri({String? subject, String? body}) {
    final params = <String, String>{};
    if (subject != null && subject.isNotEmpty) params['subject'] = subject;
    if (body != null && body.isNotEmpty) params['body'] = body;
    return Uri(
      scheme: 'mailto',
      path: supportEmail,
      queryParameters: params.isNotEmpty ? params : null,
    );
  }

  /// Direct mailto URI for inquiries to the lead developer.
  static Uri developerEmailUri({String? subject, String? body}) {
    final params = <String, String>{};
    if (subject != null && subject.isNotEmpty) params['subject'] = subject;
    if (body != null && body.isNotEmpty) params['body'] = body;
    return Uri(
      scheme: 'mailto',
      path: developerEmail,
      queryParameters: params.isNotEmpty ? params : null,
    );
  }

  // ============================================================================
  // 8. BACKEND APIS & PAYMENT GATEWAYS
  // ============================================================================

  /// Official Razorpay Orders API endpoint.
  static const String razorpayOrdersApiUrl =
      'https://api.razorpay.com/v1/orders';

  /// Subpath for the server-side Supabase Edge Function that creates orders.
  static const String edgeFunctionCreateOrder =
      '/functions/v1/create-razorpay-order';

  /// Subpath for zero-trust cryptographic signature validation.
  static const String edgeFunctionVerifyPayment =
      '/functions/v1/verify-razorpay-payment';

  // ============================================================================
  // PRIVATE HELPER
  // ============================================================================

  static String _normalizePostType(String? raw) {
    if (raw == null) return 'task';
    final lower = raw.toLowerCase().trim();
    if (lower.contains('goal')) return 'goal';
    if (lower.contains('bucket')) return 'bucket';
    if (lower.contains('diary')) return 'diary';
    if (lower.contains('post')) return 'post';
    return 'task';
  }
}
