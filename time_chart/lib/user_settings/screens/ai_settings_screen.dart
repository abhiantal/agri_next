// lib/user_settings/create_post_screens/ai_settings_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/settings_model.dart' hide ColorScheme;
import '../providers/settings_provider.dart';
import '../widgets/settings_widgets.dart';
import '../../ai_services/services/universal_ai_service.dart';
import '../../ai_services/constants/ai_constants.dart';
import '../../notifiations_alarm/tts_service.dart';
import '../../widgets/app_snackbar.dart';

class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  final _aiService = UniversalAIService();
  final _ttsService = TtsService();

  String _geminiKey = '';
  String _groqKey = '';
  String _openAiKey = '';

  @override
  void initState() {
    super.initState();
    _loadApiKeys();
  }

  Future<void> _loadApiKeys() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _geminiKey = prefs.getString('custom_gemini_api_key') ?? '';
        _groqKey = prefs.getString('custom_groq_api_key') ?? '';
        _openAiKey = prefs.getString('custom_openai_api_key') ?? '';
      });
    }
  }

  void _previewNovaVoice() async {
    await _ttsService.speakText(
      "Hello! I am Nova, your personal time and habit intelligence assistant. All systems are operational.",
      voiceType: 'nova',
    );
    AppSnackbar.info(
      title: 'NOVA Voice Demo',
      message: 'Playing Nova speech synthesis demo.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      appBar: AppBar(
        title: const Text('NOVA Command Center'),
        centerTitle: true,
        scrolledUnderElevation: 2.0,
        actions: [
          IconButton(
            tooltip: 'System Reset',
            icon: Icon(Icons.bolt, color: colorScheme.primary),
            onPressed: () {
              _aiService.clearCache();
              setState(() {});
              AppSnackbar.success(
                'System Reset',
                description: 'NOVA memory modules reinitialized.',
              );
            },
          ),
        ],
      ),
      body: Consumer<SettingsProvider>(
        builder: (context, provider, child) {
          final ai = provider.ai;

          return ListView(
            padding: EdgeInsets.fromLTRB(0, 16, 0, 48 + bottomInset),
            children: [
              // 🌌 NOVA Cosmic Hero Banner
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      colorScheme.primaryContainer.withValues(alpha: 0.8),
                      colorScheme.secondaryContainer.withValues(alpha: 0.4),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.3),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.1),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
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
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                colorScheme.primary,
                                colorScheme.secondary,
                              ],
                            ),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: colorScheme.primary.withValues(
                                  alpha: 0.4,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.auto_awesome,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      NovaBrandConstants.aiName.toUpperCase(),
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                            color: colorScheme.onSurface,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 1.5,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (ai.enabled)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.green.withValues(
                                          alpha: 0.15,
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: Colors.green.withValues(
                                            alpha: 0.5,
                                          ),
                                        ),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.check_circle,
                                            size: 10,
                                            color: Colors.green,
                                          ),
                                          SizedBox(width: 4),
                                          Text(
                                            'ONLINE',
                                            style: TextStyle(
                                              color: Colors.green,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                NovaBrandConstants.aiTagline,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: ai.enabled,
                          onChanged: (_) => provider.toggleAI(),
                          activeTrackColor: colorScheme.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colorScheme.surface.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.insights,
                            size: 20,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Empowering your day tasks, strategies, and reflections with ultra-fast intelligence.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              if (ai.enabled) ...[
                // 🗣️ NOVA Voice & Audio Briefings
                const SettingsSectionHeader(
                  title: 'NOVA VOICE MODULATOR',
                  subtitle: 'Spoken morning briefings & proactive alarms',
                  icon: Icons.record_voice_over,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.volume_up,
                      title: 'Test NOVA Voice',
                      subtitle: 'Listen to Nova speech synthesis',
                      trailing: OutlinedButton.icon(
                        onPressed: _previewNovaVoice,
                        icon: const Icon(Icons.play_arrow, size: 16),
                        label: const Text('Play Demo'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 🎭 Response Style
                const SettingsSectionHeader(
                  title: 'NEURAL PERSONA & TONE',
                  subtitle: 'Customize intelligence communication style',
                  icon: Icons.psychology,
                ),
                SettingsCard(
                  children: [
                    SettingsSegmentedControl<ResponseStyle>(
                      title: 'Response Style',
                      value: ai.responseStyle,
                      segments: const {
                        ResponseStyle.concise: 'Concise',
                        ResponseStyle.balanced: 'Balanced',
                        ResponseStyle.detailed: 'Detailed',
                      },
                      onChanged: (value) {
                        provider.updateAI(ai.copyWith(responseStyle: value));
                      },
                    ),
                    SettingsSwitchTile(
                      icon: Icons.auto_fix_high,
                      title: 'Proactive Auto Suggestions',
                      subtitle:
                          'Receive proactive assistance as you plan tasks',
                      value: ai.autoSuggestions,
                      onChanged: (value) {
                        provider.updateAI(ai.copyWith(autoSuggestions: value));
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 🔑 Frontier Cloud AI Engines & Keys
                const SettingsSectionHeader(
                  title: 'CLOUD AI ENGINES & API KEYS',
                  subtitle: 'ChatGPT & Claude quality with optional free keys',
                  icon: Icons.key_rounded,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.vpn_key_outlined,
                      title: 'Configure Custom API Keys',
                      subtitle: _geminiKey.isNotEmpty
                          ? 'Google Gemini Flash: Active'
                          : (_groqKey.isNotEmpty
                                ? 'Groq Cloud Llama 3.3 70B: Active'
                                : (_openAiKey.isNotEmpty
                                      ? 'OpenAI / OpenRouter: Active'
                                      : 'Default Zero-Key Cloud Active (Optional Keys Available)')),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => _showApiKeySheet(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // ⚡ Cache & Offline Engine
                const SettingsSectionHeader(
                  title: 'LOCAL NEURAL CACHE',
                  subtitle: 'SingleFlight request coalescing & local memory',
                  icon: Icons.speed,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.data_usage,
                      title: 'Memory Cache Entries',
                      subtitle:
                          '${_aiService.cacheEngine.size} cached responses',
                      trailing: TextButton.icon(
                        onPressed: () {
                          _aiService.clearCache();
                          setState(() {});
                          AppSnackbar.success(
                            'Cache Cleared',
                            description:
                                'Local neural memory cache successfully reinitialized.',
                          );
                        },
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('Clear Cache'),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                SettingsInfoBanner(
                  icon: Icons.power_off,
                  title: 'SYSTEM OFFLINE',
                  message:
                      'Enable NOVA to unlock smart scheduler, verification, and diary coaching.',
                  color: colorScheme.secondary,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _showApiKeySheet(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final geminiController = TextEditingController(
      text: prefs.getString('custom_gemini_api_key') ?? '',
    );
    final groqController = TextEditingController(
      text: prefs.getString('custom_groq_api_key') ?? '',
    );
    final openAiController = TextEditingController(
      text: prefs.getString('custom_openai_api_key') ?? '',
    );

    if (!context.mounted) {
      geminiController.dispose();
      groqController.dispose();
      openAiController.dispose();
      return;
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    try {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (modalCtx) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(modalCtx).viewInsets.bottom,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.5,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Icon(
                            Icons.vpn_key_rounded,
                            color: colorScheme.primary,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Frontier AI API Keys',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Optionally paste your free API keys for instant Claude & ChatGPT response speeds.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: geminiController,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText:
                              'Google Gemini API Key (Recommended - Free)',
                          hintText: 'AIzaSy...',
                          prefixIcon: const Icon(Icons.auto_awesome, size: 18),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: groqController,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: 'Groq Cloud API Key (Ultra-Fast - Free)',
                          hintText: 'gsk_...',
                          prefixIcon: const Icon(Icons.bolt_rounded, size: 18),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: openAiController,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: 'OpenAI / OpenRouter Key',
                          hintText: 'sk-...',
                          prefixIcon: const Icon(
                            Icons.smart_toy_outlined,
                            size: 18,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: () async {
                            final p = await SharedPreferences.getInstance();
                            await p.setString(
                              'custom_gemini_api_key',
                              geminiController.text.trim(),
                            );
                            await p.setString(
                              'custom_groq_api_key',
                              groqController.text.trim(),
                            );
                            await p.setString(
                              'custom_openai_api_key',
                              openAiController.text.trim(),
                            );
                            if (modalCtx.mounted &&
                                Navigator.canPop(modalCtx)) {
                              Navigator.pop(modalCtx);
                            }
                            if (mounted) {
                              await _loadApiKeys();
                            }
                            AppSnackbar.success(
                              'AI Keys Saved',
                              description:
                                  'NOVA will now utilize your custom frontier AI engine.',
                            );
                          },
                          icon: const Icon(
                            Icons.check_circle_outline,
                            size: 18,
                          ),
                          label: const Text(
                            'Save & Apply Keys',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    } finally {
      geminiController.dispose();
      groqController.dispose();
      openAiController.dispose();
    }
  }
}
