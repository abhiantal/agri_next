import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../ai_services/services/agro_mitra_service.dart';
import '../../../ai_services/constants/ai_constants.dart';
import '../../../core/theme/app_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../localization/providers/language_provider.dart';
import '../../../widgets/futuristic_loading_indicator.dart';
import '../../../widgets/app_snackbar.dart';

class AgroMitraMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final String? category;
  final String? organicTip;

  AgroMitraMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.category,
    this.organicTip,
  });
}

class AgroMitraScreen extends StatefulWidget {
  const AgroMitraScreen({super.key});

  @override
  State<AgroMitraScreen> createState() => _AgroMitraScreenState();
}

class _AgroMitraScreenState extends State<AgroMitraScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final AgroMitraService _agroMitra = AgroMitraService();

  bool _isLoading = false;

  final List<AgroMitraMessage> _messages = [
    AgroMitraMessage(
      text: 'नमस्ते! मैं AgroMitra (कृषि मित्र) हूँ - आपका 24/7 AI कृषि विशेषज्ञ।\n\nआप मुझसे फसल रोग निदान (Crop Doctor), मंडी भाव व बिक्री सलाह, खाद-उर्वरक की सही मात्रा (NPK Calculator), मौसम आधारित कृषि सलाह, अथवा सरकारी योजनाओं (PM-Kisan, KCC) के बारे में किसी भी भाषा में पूछ सकते हैं।',
      isUser: false,
      timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
      category: 'welcome',
      organicTip: 'जैविक सुरक्षा: कीट व फफूंद से बचाव हेतु 10% नीम अर्क या गौमूत्र का नियमित छिड़काव करें।',
    ),
  ];

  final List<Map<String, String>> _quickPrompts = [
    {
      'label': '🌾 फसल रोग जांच (Crop Doctor)',
      'prompt': 'टमाटर के पौधों पर काले धब्बे और पीली मुड़ती पत्तियां दिख रही हैं। क्या रोग है और क्या स्प्रे करूं?',
      'category': 'doctor',
    },
    {
      'label': '📊 मंडी बिक्री सलाह (Mandi Price)',
      'prompt': 'गेहूं का मंडी भाव ₹2,450 प्रति क्विंटल है। क्या अभी बेचना चाहिए या 2 हफ्ते रोकें?',
      'category': 'mandi',
    },
    {
      'label': '🌱 खाद व उर्वरक प्लान (Fertilizer)',
      'prompt': '2 एकड़ बासमती धान के लिए यूरिया, डीएपी और पोटाश (NPK) की सटीक मात्रा बताएं।',
      'category': 'soil',
    },
    {
      'label': '🌧️ मौसम सलाह (Weather Action)',
      'prompt': 'अगले 3 दिन में बारिश की संभावना है। क्या कीटनाशक स्प्रे करना सुरक्षित है?',
      'category': 'weather',
    },
    {
      'label': '📜 किसान क्रेडिट कार्ड (KCC)',
      'prompt': 'किसान क्रेडिट कार्ड (KCC) 4% ब्याज पर कैसे बनवाएं और किन दस्तावेजों की जरूरत है?',
      'category': 'scheme',
    },
  ];

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? predefinedText]) async {
    final text = (predefinedText ?? _textController.text).trim();
    if (text.isEmpty || _isLoading) return;

    setState(() {
      _messages.add(
        AgroMitraMessage(
          text: text,
          isUser: true,
          timestamp: DateTime.now(),
        ),
      );
      _isLoading = true;
    });

    if (predefinedText == null) {
      _textController.clear();
    }
    _scrollToBottom();

    try {
      final response = await _agroMitra.generateResponse(
        prompt: text,
        systemPrompt: AgroMitraBrandConstants.basePersona,
        contextType: AiConstants.contextChat,
      );

      final replyText = response.response;
      String? organicTip;

      if (replyText.contains('जैविक') || replyText.contains('Organic') || replyText.contains('Neem')) {
        organicTip = 'जैविक विकल्प: नीम का तेल (10,000 ppm) 3ml प्रति लीटर पानी में मिलाकर स्प्रे करें।';
      }

      setState(() {
        _messages.add(
          AgroMitraMessage(
            text: replyText,
            isUser: false,
            timestamp: DateTime.now(),
            organicTip: organicTip,
          ),
        );
        _isLoading = false;
      });
    } catch (_) {
      setState(() {
        _messages.add(
          AgroMitraMessage(
            text: 'AgroMitra ऑफ़लाइन सलाह: कृपया पौधे की नमी जांचें और शुरुआती लक्षण दिखने पर प्रभावित पत्तियों को अलग करें। नजदीकी कृषि विज्ञान केंद्र (KVK) से संपर्क करें।',
            isUser: false,
            timestamp: DateTime.now(),
            organicTip: 'प्राकृतिक सुरक्षा: नीम अर्क या राख का हल्का बुरकाव करें।',
          ),
        );
        _isLoading = false;
      });
    }

    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = context.watch<LanguageProvider>().currentLanguage;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.psychology_rounded, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  AgroMitraBrandConstants.aiName,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                Text(
                  '🌾 AI कृषि विशेषज्ञ • ${lang.nativeName}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_open_rounded, size: 14, color: Colors.white),
                SizedBox(width: 4),
                Text(
                  'निःशुल्क (Free)',
                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsivePageShell(
          child: Column(
            children: [
              // Quota & Agro Status Strip
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFA7F3D0),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_rounded, color: AppTheme.emeraldAccent, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'AgroMitra AI सक्रिय है • सभी किसानों के लिए असीमित मुफ्त सहायता',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF065F46),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.harvestGold.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '250k Free Quota',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.harvestGold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Quick Agricultural Prompts Carousel
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _quickPrompts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final item = _quickPrompts[index];
                    return ActionChip(
                      label: Text(
                        item['label']!,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white : AppTheme.primaryGreen,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
                      side: BorderSide(
                        color: AppTheme.primaryGreen.withValues(alpha: 0.3),
                      ),
                      onPressed: () => _sendMessage(item['prompt']),
                    );
                  },
                ),
              ),

              const SizedBox(height: 8),

              // Messages List
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final msg = _messages[index];
                    return _buildMessageBubble(msg, isDark);
                  },
                ),
              ),

              // Loading indicator
              if (_isLoading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const FuturisticLoadingIndicator(radius: 12),
                      const SizedBox(width: 10),
                      Text(
                        'AgroMitra विश्लेषण कर रहा है...',
                        style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),

              // Input Bar
              _buildInputBar(isDark),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(AgroMitraMessage msg, bool isDark) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(left: 48, right: 4, top: 4, bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            gradient: AppTheme.agroHeroGradient,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(4),
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryGreen.withValues(alpha: 0.2),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Text(
            msg.text,
            style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(left: 4, right: 36, top: 4, bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.eco_rounded, color: AppTheme.emeraldAccent, size: 16),
                const SizedBox(width: 6),
                const Text(
                  AgroMitraBrandConstants.aiBadge,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.emeraldAccent,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'कॉपी करें',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: msg.text));
                    AppSnackbar.success('उत्तर कॉपी कर लिया गया');
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(
              msg.text,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
              ),
            ),
            if (msg.organicTip != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppTheme.emeraldAccent.withValues(alpha: 0.15)
                      : const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppTheme.emeraldAccent.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.nature_rounded, color: AppTheme.emeraldAccent, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        msg.organicTip!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : const Color(0xFF166534),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.add_a_photo_rounded, color: AppTheme.primaryGreen),
            tooltip: 'पत्ती या फसल की फोटो जोड़ें',
            onPressed: () {
              AppSnackbar.info(title: 'Crop Doctor', message: 'पत्ती की तस्वीर अपलोड कर सटीक रोग निदान प्राप्त करें।');
            },
          ),
          Expanded(
            child: TextField(
              controller: _textController,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _sendMessage(),
              decoration: const InputDecoration(
                hintText: 'AgroMitra से कुछ भी पूछें (बोलकर या लिखकर)...',
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.mic_rounded, color: AppTheme.harvestGold),
            tooltip: 'आवाज़ से पूछें',
            onPressed: () {
              AppSnackbar.info(title: 'वॉयस इनपुट', message: 'बोलकर अपनी समस्या बताएं...');
            },
          ),
          Container(
            decoration: const BoxDecoration(
              gradient: AppTheme.agroHeroGradient,
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              tooltip: 'पूछें',
              onPressed: () => _sendMessage(),
            ),
          ),
        ],
      ),
    );
  }
}
