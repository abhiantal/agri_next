// lib/core/constants/app_links.dart
// Centralized links and URI registry for AgriNext

class AppLinks {
  AppLinks._();

  static const String appScheme = 'agrinext';
  static const String webBaseUrl = 'https://agrinext.in';

  /// Universal Web URL for Chat / Community Invite
  static String chatInviteUrl(String chatId) => '$webBaseUrl/join?c=$chatId';

  /// Custom scheme Deep Link for Chat / Community Invite
  static String chatDeepLink(String chatId) => '$appScheme://join/$chatId';

  /// Universal Web URL for a Post
  static String postUrl(String postId) => '$webBaseUrl/post/$postId';

  /// Custom scheme Deep Link for a Post
  static String postDeepLink(String postId) => '$appScheme://post/$postId';

  /// Universal Web URL for a User Profile
  static String profileUrl(String userId) => '$webBaseUrl/profile/$userId';

  /// Custom scheme Deep Link for a User Profile
  static String profileDeepLink(String userId) => '$appScheme://profile/$userId';

  /// Generates a social feed post share message
  static String postShareMessage({
    required String postId,
    String? caption,
    String? authorName,
  }) {
    final link = postUrl(postId);
    final byText = authorName != null && authorName.isNotEmpty ? ' by $authorName' : '';
    final captionText = caption != null && caption.trim().isNotEmpty
        ? '"${caption.trim()}"\n\n'
        : '';
    return '🌱 AgriNext Update$byText:\n\n'
        '$captionText'
        '$link';
  }

  /// Generates a public profile share message
  static String profileShareMessage({
    required String username,
    required String userId,
  }) {
    final link = profileUrl(userId);
    return '🌟 Check out @$username\'s profile on AgriNext!\n\n'
        '$link';
  }

  /// Generates a group or community chat invite message
  static String chatInviteMessage({
    required String groupName,
    required String chatId,
  }) {
    final link = chatInviteUrl(chatId);
    return '💬 Join "$groupName" on AgriNext!\n\n'
        'Connect with farmers, experts and community:\n'
        '$link';
  }
}
