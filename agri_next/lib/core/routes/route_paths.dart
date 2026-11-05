class RoutePaths {
  RoutePaths._();

  // Core Agricultural Modules
  static const String home = '/';
  static const String mandiPrices = '/mandi-prices';
  static const String weather = '/weather';
  static const String cropMonitoring = '/crop-monitoring';
  static const String addCropMonitoring = '/crop-monitoring/add';
  static const String cropMonitoringDetail = '/crop-monitoring/detail';
  static const String agriConnect = '/agri-connect';
  static const String agriServices = '/agri-services';
  static const String addAgriService = '/agri-services/add';
  static const String agriServiceDetail = '/agri-services/detail';
  static const String cropSelling = '/crop-selling';
  static const String addCropListing = '/crop-selling/add';
  static const String cropDetail = '/crop-selling/detail';
  static const String cropBuyer = '/crop-buyer';
  static const String cropBuyerPost = '/crop-buyer/post';
  static const String cropBuyerDetail = '/crop-buyer/detail';
  static const String farmingAi = '/farming-ai';
  static const String agroMitra = '/agro-mitra';
  static const String community = '/community';
  static const String knowledgeBase = '/knowledge-base';

  // Auth & Profile Routes
  static const String signin = '/auth/signin';
  static const String signup = '/auth/signup';
  static const String profile = '/profile';
  static const String profileOnboarding = '/profile/onboarding';
  static const String languageSelection = '/language-selection';

  // Chat & Communication Routes
  static const String chatHub = '/chats';
  static const String chatGroups = '/chats/groups';
  static const String chatCommunities = '/chats/communities';
  static const String newChat = '/chats/new';
  static const String archivedChats = '/chats/archived';
  static const String starredMessages = '/chats/starred';
  static const String chatConversation = '/chats/conversation/:chatId';
  static const String chatRoom = '/chats/room/:chatId';
  static const String inChatSearch = '/chats/search/:chatId';
  static const String chatSearchFilters = '/chats/search-filters';
  static const String searchUsers = '/chats/search-users';
  static const String reportedContent = '/chats/reported';
  static const String blockedUsers = '/chats/blocked-users';
  static const String blockedChats = '/chats/blocked';
  static const String moderationQueue = '/chats/moderation-queue';
  static const String qrCode = '/chats/qr/:chatId';
  static const String qrScanner = '/chats/qr-scanner';
  static const String chatSharedContent = '/chats/shared/:chatId';
  static const String chatWallpaper = '/chats/wallpaper/:chatId';
  static const String chatTheme = '/chats/theme/:chatId';
  static const String chatMembers = '/chats/members/:chatId';
  static const String createGroup = '/chats/group/create';
  static const String createCommunity = '/chats/community/create';
  static const String discoverCommunities = '/chats/community/discover';
  static const String communityPreview = '/chats/community-preview/:communityId';
  static const String communityDetail = '/chats/community-detail/:communityId';
  static const String communityRules = '/chats/community-rules/:communityId';
  static const String groupDetail = '/chats/group-detail/:groupId';
  static const String groupRules = '/chats/group-rules/:groupId';

  // Social & Community Routes
  static const String socialFeed = '/social';
  static const String createPost = '/social/create';
  static const String reels = '/social/reels';
  static const String savedPosts = '/social/saved';
  static const String postComments = '/social/comments/:postId';
  static const String followers = '/social/followers/:userId';
  static const String following = '/social/following/:userId';
  static const String postAnalytics = '/social/analytics/:postId';
  static const String profileAnalytics = '/social/profile-analytics/:userId';
  static const String recentViewers = '/social/recent-viewers/:postId';
}
