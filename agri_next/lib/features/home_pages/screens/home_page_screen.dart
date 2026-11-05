import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/routes/app_routes.dart';
import '../../../features/mandi_prices/providers/mandi_price_provider.dart';
import '../../../features/weather/providers/weather_provider.dart';
import '../../../localization/providers/language_provider.dart';
import '../../../localization/screens/language_selection_screen.dart';
import '../../../user_profile/create_edit_profile/profile_provider.dart';

class HomePageScreen extends StatefulWidget {
  const HomePageScreen({super.key});

  static const String routeName = 'homePage';
  static const String routePath = '/';

  @override
  State<HomePageScreen> createState() => _HomePageScreenState();
}

class _HomePageScreenState extends State<HomePageScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<WeatherProvider>().loadWeather();
      context.read<MandiPriceProvider>().loadPrices();
      context.read<ProfileProvider>().loadMyProfile();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final weatherProvider = context.watch<WeatherProvider>();
    final currentWeather = weatherProvider.currentWeather;
    final profileProvider = context.watch<ProfileProvider>();
    final myProfile = profileProvider.myProfile;
    final languageProvider = context.watch<LanguageProvider>();
    final currentLang = languageProvider.currentLanguage;

    const brandGreen = Color(0xFF2E7D32);
    const brandDarkGreen = Color(0xFF1B5E20);

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: isDark ? const Color(0xFF101915) : const Color(0xFFF4F7F4),
      drawer: _buildDrawer(context, isDark, myProfile),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // ─── Futuristic Hero App Bar ───
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            elevation: 0,
            backgroundColor: brandGreen,
            leading: IconButton(
              icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 26),
              tooltip: 'Menu',
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.dynamic_feed_rounded, color: Colors.white, size: 24),
                tooltip: 'Social Feed',
                onPressed: () => context.push(AppRoutes.socialFeed),
              ),
              IconButton(
                icon: const Icon(Icons.forum_outlined, color: Colors.white, size: 24),
                tooltip: 'Kisan Chat Hub',
                onPressed: () => context.push(AppRoutes.chatHub),
              ),
              IconButton(
                icon: const Icon(Icons.person_outline_rounded, color: Colors.white, size: 24),
                tooltip: 'My Profile',
                onPressed: () => context.push(AppRoutes.profile),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12, left: 4),
                child: InkWell(
                  onTap: () => LanguageSelectionScreen.show(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(currentLang.flagEmoji, style: const TextStyle(fontSize: 15)),
                        const SizedBox(width: 4),
                        Text(
                          currentLang.nativeName,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                        ),
                        const Icon(Icons.arrow_drop_down, color: Colors.white, size: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [brandGreen, brandDarkGreen],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 60, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.eco_rounded, color: Colors.white, size: 24),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'AgriConnect',
                                  style: GoogleFonts.interTight(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                Text(
                                  'Smart Kisan Operating Ecosystem',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const Spacer(),
                        // Weather & Mandi quick chip bar
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.wb_sunny_rounded, color: Color(0xFFFFD54F), size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  currentWeather != null
                                      ? '${currentWeather.city} • ${currentWeather.temp.toStringAsFixed(1)}°C ${currentWeather.condition}'
                                      : 'Weather: 29°C Sunny • Humidity 55%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              InkWell(
                                onTap: () => context.push(AppRoutes.weather),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    'Details →',
                                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // ─── Role Selection & Getting Started Banner ───
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [const Color(0xFF1E3A2B), const Color(0xFF14281E)]
                        : [const Color(0xFFE8F5E9), const Color(0xFFC8E6C9)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? const Color(0xFF2E7D32).withValues(alpha: 0.5) : const Color(0xFFA5D6A7),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: brandGreen.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.wifi_protected_setup_rounded, color: brandGreen, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Choose your role to get started',
                            style: GoogleFonts.interTight(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF1B5E20),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Buy produce, sell harvests, rent machinery, or monitor crops',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? Colors.white70 : const Color(0xFF2E7D32),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ─── Section 1: Crop & Service Marketplace ───
          SliverToBoxAdapter(
            child: _buildSectionHeader(
              title: 'Crop & Service Marketplace',
              hindiSubtitle: 'फसल व्यापार व सेवाएं',
              icon: Icons.storefront_rounded,
              isDark: isDark,
            ),
          ),
          SliverToBoxAdapter(
            child: _buildHorizontalCarousel(
              isDark: isDark,
              cards: [
                _MarketplaceCardData(
                  title: 'Buy Products',
                  subtitle: 'Browse and purchase fresh produce directly from farmers with verified quality',
                  badge: 'Wholesale Buyer',
                  icon: Icons.shopping_cart_rounded,
                  iconColor: const Color(0xFF2E7D32),
                  buttonLabel: 'Get Started',
                  route: AppRoutes.cropBuyer,
                ),
                _MarketplaceCardData(
                  title: 'Sell Your Crops',
                  subtitle: 'List your harvest and connect directly with institutional buyers and millers',
                  badge: 'Farmer Exchange',
                  icon: Icons.agriculture_rounded,
                  iconColor: const Color(0xFF388E3C),
                  buttonLabel: 'List Harvest',
                  route: AppRoutes.cropSelling,
                ),
                _MarketplaceCardData(
                  title: 'Offer & Rent Services',
                  subtitle: 'Rent drone sprayers, harvesters, tractors, soil testing labs & farm machinery',
                  badge: 'Machinery Hub',
                  icon: Icons.handyman_rounded,
                  iconColor: const Color(0xFF00796B),
                  buttonLabel: 'Rent Tools',
                  route: AppRoutes.agriServices,
                ),
                _MarketplaceCardData(
                  title: 'Crop & Field Monitoring',
                  subtitle: 'Precision telemetry: Days After Sowing, NDVI canopy, soil moisture & pest risk',
                  badge: 'Field Telemetry',
                  icon: Icons.satellite_alt_rounded,
                  iconColor: const Color(0xFF0288D1),
                  buttonLabel: 'Open Field Monitor',
                  route: AppRoutes.cropMonitoring,
                ),
              ],
            ),
          ),

          // ─── Section 2: Weather & Crop Market Prices ───
          SliverToBoxAdapter(
            child: _buildSectionHeader(
              title: 'Weather & Crop Market Prices',
              hindiSubtitle: 'मौसम व मंडी भाव',
              icon: Icons.cloud_sync_rounded,
              isDark: isDark,
            ),
          ),
          SliverToBoxAdapter(
            child: _buildHorizontalCarousel(
              isDark: isDark,
              cards: [
                _MarketplaceCardData(
                  title: '🌱 Current Weather',
                  subtitle: 'Get accurate microclimate forecasts, precipitation probability & sowing alerts',
                  badge: 'Forecast Radar',
                  icon: Icons.wb_sunny_rounded,
                  iconColor: const Color(0xFFF57C00),
                  buttonLabel: 'Check Weather',
                  route: AppRoutes.weather,
                ),
                _MarketplaceCardData(
                  title: '💰 Crop Market Prices',
                  subtitle: 'View live mandi spot prices, daily arrivals & trading trends across regional APMCs',
                  badge: 'Live APMC Mandi',
                  icon: Icons.currency_rupee_rounded,
                  iconColor: const Color(0xFF2E7D32),
                  buttonLabel: 'Check Mandi Prices',
                  route: AppRoutes.mandiPrices,
                ),
              ],
            ),
          ),

          // ─── Section 3: Kisan Chat & Community Network ───
          SliverToBoxAdapter(
            child: _buildSectionHeader(
              title: 'Kisan Chat & Communities',
              hindiSubtitle: 'किसान संवाद व समूह',
              icon: Icons.forum_rounded,
              isDark: isDark,
            ),
          ),
          SliverToBoxAdapter(
            child: _buildHorizontalCarousel(
              isDark: isDark,
              cards: [
                _MarketplaceCardData(
                  title: '💬 Kisan Chat Hub',
                  subtitle: 'Instant messaging, audio notes, crop trading negotiations & offline sync',
                  badge: 'Live Messaging',
                  icon: Icons.chat_bubble_rounded,
                  iconColor: const Color(0xFF00897B),
                  buttonLabel: 'Open Chats',
                  route: AppRoutes.chatHub,
                ),
                _MarketplaceCardData(
                  title: '👥 Farmer Community Network',
                  subtitle: 'Discover agronomy communities, expert advice circles & regional crop clubs',
                  badge: 'Community Hub',
                  icon: Icons.groups_rounded,
                  iconColor: const Color(0xFF5E35B1),
                  buttonLabel: 'Discover Groups',
                  route: AppRoutes.community,
                ),
              ],
            ),
          ),

          // ─── Section 4: Agri Help & AI Advisor ───
          SliverToBoxAdapter(
            child: _buildSectionHeader(
              title: 'Agri Help & AI Advisor',
              hindiSubtitle: 'कृषि मित्र व सलाहकार',
              icon: Icons.psychology_rounded,
              isDark: isDark,
            ),
          ),
          SliverToBoxAdapter(
            child: _buildHorizontalCarousel(
              isDark: isDark,
              cards: [
                _MarketplaceCardData(
                  title: '🤖 Farming AI Solutions (Agro Mitra)',
                  subtitle: 'Submit crop disease photos or symptoms and receive instant treatment advisories',
                  badge: 'AI Diagnostic',
                  icon: Icons.smart_toy_rounded,
                  iconColor: const Color(0xFF1E88E5),
                  buttonLabel: 'AI Solution',
                  route: AppRoutes.agroMitra,
                ),
                _MarketplaceCardData(
                  title: '📚 Agronomy Knowledge Base',
                  subtitle: 'Verified crop management guides, organic pest controls & government schemes',
                  badge: 'Kisan Library',
                  icon: Icons.menu_book_rounded,
                  iconColor: const Color(0xFF6D4C41),
                  buttonLabel: 'Open Library',
                  route: AppRoutes.knowledgeBase,
                ),
              ],
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 36)),
        ],
      ),
    );
  }

  // ─── Section Header ───
  Widget _buildSectionHeader({
    required String title,
    required String hindiSubtitle,
    required IconData icon,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF2E7D32), size: 20),
          const SizedBox(width: 8),
          Text(
            title,
            style: GoogleFonts.interTight(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '($hindiSubtitle)',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white60 : const Color(0xFF2E7D32),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Horizontal Scrollable Card Carousel ───
  Widget _buildHorizontalCarousel({
    required bool isDark,
    required List<_MarketplaceCardData> cards,
  }) {
    return SizedBox(
      height: 220,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: cards.length,
        separatorBuilder: (context, index) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final data = cards[index];
          return _buildCardItem(context, data, isDark);
        },
      ),
    );
  }

  // ─── Individual Carousel Card ───
  Widget _buildCardItem(
    BuildContext context,
    _MarketplaceCardData data,
    bool isDark,
  ) {
    return Container(
      width: 320,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A2621) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0xFF2D3E35) : const Color(0xFFE2E8F0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.3) : const Color(0x0C000000),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: data.iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(data.icon, color: data.iconColor, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            data.title,
                            style: GoogleFonts.interTight(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: data.iconColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        data.badge,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: data.iconColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Text(
              data.subtitle,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                height: 1.35,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 40,
            child: ElevatedButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                context.push(data.route);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E7D32),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              child: Text(
                data.buttonLabel,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Drawer Menu ───
  Widget _buildDrawer(
    BuildContext context,
    bool isDark,
    dynamic myProfile,
  ) {
    const brandGreen = Color(0xFF2E7D32);

    return Drawer(
      backgroundColor: isDark ? const Color(0xFF131D18) : Colors.white,
      child: Column(
        children: [
          // Drawer Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 50, 18, 20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF2E7D32), Color(0xFF1B5E20)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: Colors.white.withValues(alpha: 0.25),
                      child: const Icon(Icons.person, color: Colors.white, size: 32),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            myProfile?.displayName ?? 'Abhi Antal',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            myProfile?.username != null ? '@${myProfile.username}' : 'Farmer & Aggregator',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    '🌱 Verified Kisan Profile',
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),

          // Drawer Navigation Items
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                _buildDrawerItem(
                  icon: Icons.storefront_rounded,
                  title: 'Crop & Service Marketplace',
                  subtitle: 'Buy produce, sell harvests, rentals',
                  onTap: () {
                    Navigator.pop(context);
                    context.push(AppRoutes.cropSelling);
                  },
                ),
                _buildDrawerItem(
                  icon: Icons.satellite_alt_rounded,
                  title: 'Crop & Field Monitoring',
                  subtitle: 'Live soil moisture, DAS & NDVI vitals',
                  onTap: () {
                    Navigator.pop(context);
                    context.push(AppRoutes.cropMonitoring);
                  },
                ),
                _buildDrawerItem(
                  icon: Icons.forum_rounded,
                  title: 'Kisan Chat & Communities',
                  subtitle: 'Real-time discussions & trader groups',
                  onTap: () {
                    Navigator.pop(context);
                    context.push(AppRoutes.chatHub);
                  },
                ),
                _buildDrawerItem(
                  icon: Icons.psychology_rounded,
                  title: 'Agro Mitra AI Advisor',
                  subtitle: 'Crop disease diagnostics & advice',
                  onTap: () {
                    Navigator.pop(context);
                    context.push(AppRoutes.agroMitra);
                  },
                ),
                _buildDrawerItem(
                  icon: Icons.currency_rupee_rounded,
                  title: 'Mandi Rates & Weather',
                  subtitle: 'Live agricultural commodity prices',
                  onTap: () {
                    Navigator.pop(context);
                    context.push(AppRoutes.mandiPrices);
                  },
                ),
                _buildDrawerItem(
                  icon: Icons.menu_book_rounded,
                  title: 'Agri Knowledge Base',
                  subtitle: 'Crop cultivation guides & advisory',
                  onTap: () {
                    Navigator.pop(context);
                    context.push(AppRoutes.knowledgeBase);
                  },
                ),
                const Divider(height: 24),
                _buildDrawerItem(
                  icon: Icons.person_rounded,
                  title: 'My Profile & Account',
                  subtitle: 'Manage farm vitals & settings',
                  onTap: () {
                    Navigator.pop(context);
                    context.push(AppRoutes.profile);
                  },
                ),
              ],
            ),
          ),

          // Footer with language switch
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      LanguageSelectionScreen.show(context);
                    },
                    icon: const Icon(Icons.language_rounded, size: 18),
                    label: const Text('Change Language'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: brandGreen,
                      side: const BorderSide(color: brandGreen),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawerItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF2E7D32).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: const Color(0xFF2E7D32), size: 20),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
      dense: true,
      onTap: onTap,
    );
  }
}

class _MarketplaceCardData {
  final String title;
  final String subtitle;
  final String badge;
  final IconData icon;
  final Color iconColor;
  final String buttonLabel;
  final String route;

  const _MarketplaceCardData({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.iconColor,
    required this.buttonLabel,
    required this.route,
  });
}
