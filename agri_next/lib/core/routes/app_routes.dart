import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../Authentication/screens/signin_screen.dart';
import '../../Authentication/screens/signup_screen.dart';
import '../../features/agro_mitra/screens/agro_mitra_screen.dart';
import '../../features/crop_monitoring/models/crop_monitoring_model.dart';
import '../../features/crop_monitoring/screens/add_crop_screen.dart';
import '../../features/crop_monitoring/screens/crop_monitoring_dashboard_screen.dart';
import '../../features/crop_monitoring/screens/monitored_crop_detail_screen.dart';
import '../../features/agri_services/models/agri_service_model.dart';
import '../../features/agri_services/screens/add_service_screen.dart';
import '../../features/agri_services/screens/service_detail_screen.dart';
import '../../features/agri_services/screens/services_marketplace_screen.dart';
import '../../features/crop_buyer/models/buyer_requirement_model.dart';
import '../../features/crop_buyer/screens/buyer_marketplace_screen.dart';
import '../../features/crop_buyer/screens/buyer_requirement_detail_screen.dart';
import '../../features/crop_buyer/screens/post_buyer_requirement_screen.dart';
import '../../features/crop_selling/models/crop_listing_model.dart';
import '../../features/crop_selling/screens/add_crop_listing_screen.dart';
import '../../features/crop_selling/screens/crop_detail_screen.dart';
import '../../features/crop_selling/screens/crop_marketplace_screen.dart';
import '../../features/mandi_prices/screens/mandi_prices_screen.dart';
import '../../features/weather/screens/weather_screen.dart';
import '../../features/home_pages/screens/home_page_screen.dart';
import '../../user_profile/create_edit_profile/profile_onboarding.dart';
import '../../user_profile/view_profile/profile_screen.dart';
import '../../localization/screens/language_selection_screen.dart';

import '../../features/chats/screens/home/chat_hub_screen.dart';
import '../../features/chats/screens/home/archived_chats_screen.dart';
import '../../features/chats/screens/home/starred_messages_screen.dart';
import '../../features/chats/screens/profile/new_chat_screen.dart';
import '../../features/chats/screens/conversation/chat_conversation_screen.dart';
import '../../features/chats/screens/conversation/chat_dispatcher_screen.dart';
import '../../features/chats/screens/search/in_chat_search_screen.dart';
import '../../features/chats/screens/search/chat_search_filters_screen.dart';
import '../../features/chats/screens/search/global_search_screen.dart';
import '../../features/chats/screens/moderation/reported_content_screen.dart';
import '../../features/chats/screens/moderation/blocked_users_screen.dart';
import '../../features/chats/screens/moderation/blocked_chats_screen.dart';
import '../../features/chats/screens/moderation/moderation_queue_screen.dart';
import '../../features/chats/screens/invites/qr_code_screen.dart';
import '../../features/chats/screens/invites/qr_scanner_screen.dart';
import '../../features/chats/screens/media/chat_shared_content_screen.dart';
import '../../features/chats/screens/info/chat_wallpaper_screen.dart';
import '../../features/chats/screens/info/chat_theme_screen.dart';
import '../../features/chats/screens/info/chat_members_screen.dart';
import '../../features/chats/screens/create/group/create_group_screen.dart';
import '../../features/chats/screens/create/group/group_detail_screen.dart';
import '../../features/chats/screens/create/group/group_permissions_screen.dart';
import '../../features/chats/screens/create/community/create_community_screen.dart';
import '../../features/chats/screens/create/community/community_detail_screen.dart';
import '../../features/chats/screens/create/community/community_permissions_screen.dart';
import '../../features/chats/screens/moderation/discover_communities_screen.dart';
import '../../features/chats/screens/moderation/community_preview_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/social/feed/screens/feed_screen.dart';
import '../../features/social/create_post_screens/create_post_screen.dart';
import '../../features/social/reels/screens/reels_screen.dart';
import '../../features/social/saves/screens/saved_posts_screen.dart';
import '../../features/social/comments/screens/comments_screen.dart';
import '../../features/social/follow/widgets/followers_screen.dart';
import '../../features/social/follow/widgets/following_screen.dart';
import '../../features/social/views/screens/post_analytics_screen.dart';
import '../../features/social/views/screens/profile_analytics_screen.dart';
import '../../features/social/views/screens/recent_viewers_screen.dart';
import '../../features/social/post/models/post_model.dart';
import 'route_paths.dart';
export 'route_paths.dart';

class AppRoutes {
  AppRoutes._();

  // Core Agricultural Modules
  static const String home = RoutePaths.home;
  static const String mandiPrices = RoutePaths.mandiPrices;
  static const String weather = RoutePaths.weather;
  static const String cropMonitoring = RoutePaths.cropMonitoring;
  static const String addCropMonitoring = RoutePaths.addCropMonitoring;
  static const String cropMonitoringDetail = RoutePaths.cropMonitoringDetail;
  static const String agriConnect = RoutePaths.agriConnect;
  static const String agriServices = RoutePaths.agriServices;
  static const String addAgriService = RoutePaths.addAgriService;
  static const String agriServiceDetail = RoutePaths.agriServiceDetail;
  static const String cropSelling = RoutePaths.cropSelling;
  static const String addCropListing = RoutePaths.addCropListing;
  static const String cropDetail = RoutePaths.cropDetail;
  static const String cropBuyer = RoutePaths.cropBuyer;
  static const String cropBuyerPost = RoutePaths.cropBuyerPost;
  static const String cropBuyerDetail = RoutePaths.cropBuyerDetail;
  static const String farmingAi = RoutePaths.farmingAi;
  static const String agroMitra = RoutePaths.agroMitra;
  static const String community = RoutePaths.community;
  static const String knowledgeBase = RoutePaths.knowledgeBase;
  static const String signin = RoutePaths.signin;
  static const String signup = RoutePaths.signup;
  static const String profile = RoutePaths.profile;
  static const String profileOnboarding = RoutePaths.profileOnboarding;
  static const String languageSelection = RoutePaths.languageSelection;

  // Chat Routes
  static const String chatHub = RoutePaths.chatHub;
  static const String newChat = RoutePaths.newChat;
  static const String archivedChats = RoutePaths.archivedChats;
  static const String starredMessages = RoutePaths.starredMessages;
  static const String createGroup = RoutePaths.createGroup;
  static const String createCommunity = RoutePaths.createCommunity;
  static const String discoverCommunities = RoutePaths.discoverCommunities;
  static const String qrScanner = RoutePaths.qrScanner;
  static const String blockedChats = RoutePaths.blockedChats;
  static const String blockedUsers = RoutePaths.blockedUsers;

  // Social & Community Routes
  static const String socialFeed = RoutePaths.socialFeed;
  static const String createPost = RoutePaths.createPost;
  static const String reels = RoutePaths.reels;
  static const String savedPosts = RoutePaths.savedPosts;
  static const String postComments = RoutePaths.postComments;
  static const String followers = RoutePaths.followers;
  static const String following = RoutePaths.following;
  static const String postAnalytics = RoutePaths.postAnalytics;
  static const String profileAnalytics = RoutePaths.profileAnalytics;
  static const String recentViewers = RoutePaths.recentViewers;

  static final GoRouter router = GoRouter(
    initialLocation: home,
    routes: [
      GoRoute(
        path: home,
        name: 'home',
        builder: (context, state) => const HomePageScreen(),
      ),
      GoRoute(
        path: mandiPrices,
        name: 'mandi_prices',
        builder: (context, state) => const MandiPricesScreen(),
      ),
      GoRoute(
        path: weather,
        name: 'weather',
        builder: (context, state) => const WeatherScreen(),
      ),
      GoRoute(
        path: cropMonitoring,
        name: 'crop_monitoring',
        builder: (context, state) => const CropMonitoringDashboardScreen(),
      ),
      GoRoute(
        path: addCropMonitoring,
        name: 'add_crop_monitoring',
        builder: (context, state) => const AddCropScreen(),
      ),
      GoRoute(
        path: cropMonitoringDetail,
        name: 'crop_monitoring_detail',
        builder: (context, state) {
          final crop = state.extra as MonitoredCropModel?;
          if (crop == null) {
            return const CropMonitoringDashboardScreen();
          }
          return MonitoredCropDetailScreen(crop: crop);
        },
      ),
      GoRoute(
        path: agriConnect,
        name: 'agri_connect',
        builder: (context, state) => const ServicesMarketplaceScreen(),
      ),
      GoRoute(
        path: agriServices,
        name: 'agri_services',
        builder: (context, state) => const ServicesMarketplaceScreen(),
      ),
      GoRoute(
        path: addAgriService,
        name: 'add_agri_service',
        builder: (context, state) => const AddServiceScreen(),
      ),
      GoRoute(
        path: agriServiceDetail,
        name: 'agri_service_detail',
        builder: (context, state) {
          final srv = state.extra as AgriServiceModel?;
          if (srv == null) {
            return const ServicesMarketplaceScreen();
          }
          return ServiceDetailScreen(service: srv);
        },
      ),
      GoRoute(
        path: cropSelling,
        name: 'crop_selling',
        builder: (context, state) => const CropMarketplaceScreen(),
      ),
      GoRoute(
        path: addCropListing,
        name: 'add_crop_listing',
        builder: (context, state) => const AddCropListingScreen(),
      ),
      GoRoute(
        path: cropDetail,
        name: 'crop_detail',
        builder: (context, state) {
          final listing = state.extra as CropListingModel?;
          if (listing == null) {
            return const CropMarketplaceScreen();
          }
          return CropDetailScreen(listing: listing);
        },
      ),
      GoRoute(
        path: cropBuyer,
        name: 'crop_buyer',
        builder: (context, state) => const BuyerMarketplaceScreen(),
      ),
      GoRoute(
        path: cropBuyerPost,
        name: 'crop_buyer_post',
        builder: (context, state) => const PostBuyerRequirementScreen(),
      ),
      GoRoute(
        path: cropBuyerDetail,
        name: 'crop_buyer_detail',
        builder: (context, state) {
          final req = state.extra as BuyerRequirementModel?;
          if (req == null) {
            return const BuyerMarketplaceScreen();
          }
          return BuyerRequirementDetailScreen(requirement: req);
        },
      ),
      GoRoute(
        path: farmingAi,
        name: 'farming_ai',
        builder: (context, state) => const AgroMitraScreen(),
      ),
      GoRoute(
        path: agroMitra,
        name: 'agro_mitra',
        builder: (context, state) => const AgroMitraScreen(),
      ),
      GoRoute(
        path: community,
        name: 'community',
        builder: (context, state) =>
            const ChatHubScreen(initialTab: ChatHubTab.communities),
      ),
      GoRoute(
        path: chatHub,
        name: 'chatHubScreen',
        builder: (context, state) => const ChatHubScreen(),
      ),
      GoRoute(
        path: '/chats/groups',
        name: 'groupHomeScreen',
        builder: (context, state) =>
            const ChatHubScreen(initialTab: ChatHubTab.groups),
      ),
      GoRoute(
        path: '/chats/communities',
        name: 'communityHomeScreen',
        builder: (context, state) =>
            const ChatHubScreen(initialTab: ChatHubTab.communities),
      ),
      GoRoute(
        path: archivedChats,
        name: 'archivedChatsScreen',
        builder: (context, state) => const ArchivedChatsScreen(),
      ),
      GoRoute(
        path: starredMessages,
        name: 'starredMessagesScreen',
        builder: (context, state) => const StarredMessagesScreen(),
      ),
      GoRoute(
        path: newChat,
        name: 'newChatScreen',
        builder: (context, state) => const NewChatScreen(),
      ),
      GoRoute(
        path: '/chats/conversation/:chatId',
        name: 'chatConversationScreen',
        builder: (context, state) {
          final chatId = state.pathParameters['chatId']!;
          final extra = state.extra as Map<String, dynamic>?;
          return ChatConversationScreen(
            chatId: chatId,
            initialTargetMessageId: extra?['targetMessageId'] as String?,
          );
        },
      ),
      GoRoute(
        path: '/chats/room/:chatId',
        name: 'chatRoomScreen',
        builder: (context, state) {
          final chatId = state.pathParameters['chatId']!;
          return ChatDispatcherScreen(chatId: chatId);
        },
      ),
      GoRoute(
        path: '/chats/search/:chatId',
        name: 'inChatSearchScreen',
        builder: (context, state) {
          final chatId = state.pathParameters['chatId']!;
          final chatName = state.uri.queryParameters['chatName'];
          return InChatSearchScreen(chatId: chatId, chatName: chatName);
        },
      ),
      GoRoute(
        path: '/chats/search-filters',
        name: 'chatSearchFiltersScreen',
        builder: (context, state) => const ChatSearchFiltersScreen(),
      ),
      GoRoute(
        path: '/chats/search-users',
        name: 'searchUsersScreen',
        builder: (context, state) => const GlobalSearchScreen(),
      ),
      GoRoute(
        path: '/chats/reported',
        name: 'reportedContentScreen',
        builder: (context, state) => const ReportedContentScreen(),
      ),
      GoRoute(
        path: blockedUsers,
        name: 'blockedUsersScreen',
        builder: (context, state) => const BlockedUsersScreen(),
      ),
      GoRoute(
        path: blockedChats,
        name: 'blockedChatsScreen',
        builder: (context, state) => const BlockedChatsScreen(),
      ),
      GoRoute(
        path: '/chats/moderation-queue',
        name: 'moderationQueueScreen',
        builder: (context, state) => const ModerationQueueScreen(),
      ),
      GoRoute(
        path: '/chats/qr/:chatId',
        name: 'qrCodeScreen',
        builder: (context, state) {
          final chatId = state.pathParameters['chatId']!;
          return QrCodeScreen(chatId: chatId);
        },
      ),
      GoRoute(
        path: qrScanner,
        name: 'qrScannerScreen',
        builder: (context, state) => const QrScannerScreen(),
      ),
      GoRoute(
        path: '/chats/shared/:chatId',
        name: 'chatSharedContentScreen',
        builder: (context, state) {
          final chatId = state.pathParameters['chatId']!;
          final extra = state.extra as Map<String, dynamic>?;
          return ChatSharedContentScreen(
            chatId: chatId,
            chatName: extra?['chatName'],
            initialIndex: extra?['initialIndex'] as int? ?? 0,
          );
        },
      ),
      GoRoute(
        path: '/chats/wallpaper/:chatId',
        name: 'chatWallpaperScreen',
        builder: (context, state) {
          final chatId = state.pathParameters['chatId']!;
          return ChatWallpaperScreen(chatId: chatId);
        },
      ),
      GoRoute(
        path: '/chats/theme/:chatId',
        name: 'chatThemeScreen',
        builder: (context, state) {
          final chatId = state.pathParameters['chatId']!;
          return ChatThemeScreen(chatId: chatId);
        },
      ),
      GoRoute(
        path: '/chats/members/:chatId',
        name: 'chatMembersScreen',
        builder: (context, state) {
          final chatId = state.pathParameters['chatId']!;
          return ChatMembersScreen(chatId: chatId);
        },
      ),
      GoRoute(
        path: createGroup,
        name: 'createGroupScreen',
        builder: (context, state) => const CreateGroupScreen(),
      ),
      GoRoute(
        path: createCommunity,
        name: 'createCommunityScreen',
        builder: (context, state) => const CreateCommunityScreen(),
      ),
      GoRoute(
        path: discoverCommunities,
        name: 'discoverCommunitiesScreen',
        builder: (context, state) => const DiscoverCommunitiesScreen(),
      ),
      GoRoute(
        path: '/chats/community-preview/:communityId',
        name: 'communityPreviewScreen',
        builder: (context, state) {
          final id = state.pathParameters['communityId']!;
          return CommunityPreviewScreen(communityId: id);
        },
      ),
      GoRoute(
        path: '/chats/community-detail/:communityId',
        name: 'communityDetailScreen',
        builder: (context, state) {
          final id = state.pathParameters['communityId']!;
          return CommunityDetailScreen(communityId: id);
        },
      ),
      GoRoute(
        path: '/chats/community-rules/:communityId',
        name: 'communityRulesPage',
        builder: (context, state) {
          final id = state.pathParameters['communityId']!;
          return CommunityPermissionsScreen(communityId: id);
        },
      ),
      GoRoute(
        path: '/chats/group-detail/:groupId',
        name: 'groupDetailScreen',
        builder: (context, state) {
          final id = state.pathParameters['groupId']!;
          return GroupDetailScreen(groupId: id);
        },
      ),
      GoRoute(
        path: '/chats/group-rules/:groupId',
        name: 'groupRulesScreen',
        builder: (context, state) {
          final id = state.pathParameters['groupId']!;
          return GroupPermissionsScreen(groupId: id);
        },
      ),
      GoRoute(
        path: knowledgeBase,
        name: 'knowledge_base',
        builder: (context, state) =>
            const PlaceholderScaffold(title: 'Knowledge Base'),
      ),
      GoRoute(
        path: signin,
        name: 'signin',
        builder: (context, state) => const SignInScreen(),
      ),
      GoRoute(
        path: signup,
        name: 'signup',
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: profile,
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: profileOnboarding,
        name: 'profile_onboarding',
        builder: (context, state) => const ProfileOnboardingScreen(),
      ),
      GoRoute(
        path: languageSelection,
        name: 'language_selection',
        builder: (context, state) => const LanguageSelectionScreen(),
      ),
      GoRoute(
        path: socialFeed,
        name: 'socialFeed',
        builder: (context, state) {
          final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
          return FeedScreen(currentUserId: uid);
        },
      ),
      GoRoute(
        path: createPost,
        name: 'createPost',
        builder: (context, state) {
          final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
          final editPost = state.extra is PostModel ? state.extra as PostModel : null;
          return CreatePostScreen(currentUserId: uid, editPost: editPost);
        },
      ),
      GoRoute(
        path: reels,
        name: 'reels',
        builder: (context, state) {
          final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
          return ReelsScreen(currentUserId: uid);
        },
      ),
      GoRoute(
        path: savedPosts,
        name: 'savedPosts',
        builder: (context, state) {
          final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
          return SavedPostsScreen(userId: uid);
        },
      ),
      GoRoute(
        path: postComments,
        name: 'postComments',
        builder: (context, state) {
          final postId = state.pathParameters['postId'] ?? '';
          final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
          return CommentsScreen(
            targetType: 'post',
            targetId: postId,
            currentUserId: uid,
          );
        },
      ),
      GoRoute(
        path: followers,
        name: 'followers',
        builder: (context, state) {
          final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
          final userId = state.pathParameters['userId'] ?? uid;
          return FollowersScreen(
            userId: userId,
            currentUserId: uid,
          );
        },
      ),
      GoRoute(
        path: following,
        name: 'following',
        builder: (context, state) {
          final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
          final userId = state.pathParameters['userId'] ?? uid;
          return FollowingScreen(
            userId: userId,
            currentUserId: uid,
          );
        },
      ),
      GoRoute(
        path: postAnalytics,
        name: 'postAnalytics',
        builder: (context, state) {
          final postId = state.pathParameters['postId'] ?? '';
          final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
          final post = state.extra is PostModel ? state.extra as PostModel : null;
          return PostAnalyticsScreen(
            postId: postId,
            postOwnerId: post?.userId ?? uid,
            currentUserId: uid,
            post: post,
          );
        },
      ),
      GoRoute(
        path: profileAnalytics,
        name: 'profileAnalytics',
        builder: (context, state) {
          final userId = state.pathParameters['userId'] ?? (Supabase.instance.client.auth.currentUser?.id ?? '');
          return ProfileAnalyticsScreen(userId: userId);
        },
      ),
      GoRoute(
        path: recentViewers,
        name: 'recentViewers',
        builder: (context, state) {
          final postId = state.pathParameters['postId'] ?? '';
          final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
          final post = state.extra is PostModel ? state.extra as PostModel : null;
          return RecentViewersScreen(
            postId: postId,
            postOwnerId: post?.userId ?? uid,
            currentUserId: uid,
          );
        },
      ),
    ],
    errorBuilder: (context, state) =>
        Scaffold(body: Center(child: Text('Page not found: '))),
  );
}

class PlaceholderScaffold extends StatelessWidget {
  final String title;
  const PlaceholderScaffold({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Text(
          ' Screen\n(Ready for implementation)',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
      ),
    );
  }
}
