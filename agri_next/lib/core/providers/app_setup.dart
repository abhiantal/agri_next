import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../../Authentication/provider/auth_provider.dart';
import '../../features/agri_services/providers/agri_services_provider.dart';
import '../../features/mandi_prices/providers/mandi_price_provider.dart';
import '../../features/weather/providers/weather_provider.dart';
import '../../features/crop_buyer/providers/crop_buyer_provider.dart';
import '../../features/crop_monitoring/providers/crop_monitoring_provider.dart';
import '../../features/crop_selling/providers/crop_selling_provider.dart';
import '../../localization/providers/language_provider.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';

import '../../features/chats/providers/chat_provider.dart';
import '../../features/chats/providers/chat_member_provider.dart';
import '../../features/chats/providers/chat_message_provider.dart';
import '../../features/chats/providers/chat_attachment_provider.dart';
import '../../features/chats/providers/chat_invite_provider.dart';
import '../../features/chats/providers/chat_ui_provider.dart';
import '../../features/chats/repositories/chat_repository.dart';
import '../../features/chats/repositories/chat_member_repository.dart';
import '../../features/chats/repositories/chat_message_repository.dart';
import '../../features/chats/repositories/chat_attachment_repository.dart';
import '../../features/chats/repositories/chat_invite_repository.dart';

import '../../features/social/comments/providers/comment_provider.dart';
import '../../features/social/follow/providers/follow_provider.dart';
import '../../features/social/reactions/providers/reaction_provider.dart';
import '../../features/social/post/providers/post_provider.dart';
import '../../features/social/post/providers/post_ui_provider.dart';
import '../../features/social/saves/providers/save_provider.dart';
import '../../features/social/views/providers/post_view_provider.dart';

class AppSetup {
  AppSetup._();

  static List<SingleChildWidget> get providers => [
    ChangeNotifierProvider(create: (_) => LanguageProvider()),
    ChangeNotifierProvider(create: (_) => AuthProvider()),
    ChangeNotifierProvider(create: (_) => ProfileProvider()),
    ChangeNotifierProvider(create: (_) => AgriServicesProvider()),
    ChangeNotifierProvider(create: (_) => CropMonitoringProvider()),
    ChangeNotifierProvider(create: (_) => CropSellingProvider()),
    ChangeNotifierProvider(create: (_) => CropBuyerProvider()),
    ChangeNotifierProvider(create: (_) => MandiPriceProvider()),
    ChangeNotifierProvider(create: (_) => WeatherProvider()),

    // Repositories
    Provider<ChatRepository>(create: (_) => ChatRepository()),
    Provider<ChatMemberRepository>(create: (_) => ChatMemberRepository()),
    Provider<ChatMessageRepository>(create: (_) => ChatMessageRepository()),
    Provider<ChatAttachmentRepository>(create: (_) => ChatAttachmentRepository()),
    Provider<ChatInviteRepository>(create: (_) => ChatInviteRepository()),

    // Chat Providers
    ChangeNotifierProxyProvider<AuthProvider, ChatProvider>(
      create: (_) => ChatProvider(
        chatRepo: ChatRepository(),
        memberRepo: ChatMemberRepository(),
      ),
      update: (_, auth, chatProvider) {
        final p = chatProvider!;
        final uid = auth.currentUser?.id;
        if (uid != null) {
          p.initialize(userId: uid);
        } else {
          p.clear();
        }
        return p;
      },
      lazy: true,
    ),
    ChangeNotifierProvider<ChatMemberProvider>(
      create: (_) => ChatMemberProvider(repository: ChatMemberRepository()),
      lazy: true,
    ),
    ChangeNotifierProxyProvider<AuthProvider, ChatMessageProvider>(
      create: (_) => ChatMessageProvider(
        messageRepo: ChatMessageRepository(),
        chatRepo: ChatRepository(),
        memberRepo: ChatMemberRepository(),
      ),
      update: (_, auth, provider) {
        final p = provider!;
        final uid = auth.currentUser?.id;
        if (uid != null) {
          p.initialize(userId: uid);
        } else {
          p.clear();
        }
        return p;
      },
      lazy: true,
    ),
    ChangeNotifierProxyProvider<AuthProvider, ChatAttachmentProvider>(
      create: (_) => ChatAttachmentProvider(
        attachmentRepo: ChatAttachmentRepository(),
        chatRepo: ChatRepository(),
      ),
      update: (_, auth, provider) {
        if (auth.currentUser?.id != null && !provider!.initialized) {
          provider.initialize();
        }
        return provider!;
      },
      lazy: true,
    ),
    ChangeNotifierProvider<ChatInviteProvider>(
      create: (_) => ChatInviteProvider(repository: ChatInviteRepository()),
      lazy: true,
    ),
    ChangeNotifierProvider<ChatUIProvider>(
      create: (_) {
        final p = ChatUIProvider();
        WidgetsBinding.instance.addPostFrameCallback((_) => p.initialize());
        return p;
      },
      lazy: true,
    ),

    // Social Providers
    ChangeNotifierProvider<CommentProvider>(
      create: (_) => CommentProvider(),
      lazy: true,
    ),
    ChangeNotifierProvider<FollowProvider>(
      create: (_) => FollowProvider(),
      lazy: true,
    ),
    ChangeNotifierProvider<ReactionProvider>(
      create: (_) => ReactionProvider(),
      lazy: true,
    ),
    ChangeNotifierProvider<PostProvider>(
      create: (_) => PostProvider(),
      lazy: true,
    ),
    ChangeNotifierProvider<PostUIProvider>(
      create: (_) => PostUIProvider(),
      lazy: true,
    ),
    ChangeNotifierProvider<SaveProvider>(
      create: (_) => SaveProvider(),
      lazy: true,
    ),
    ChangeNotifierProvider<PostViewProvider>(
      create: (_) => PostViewProvider(),
      lazy: true,
    ),
  ];

  static Widget buildRoot({required Widget child}) {
    return MultiProvider(providers: providers, child: child);
  }
}
