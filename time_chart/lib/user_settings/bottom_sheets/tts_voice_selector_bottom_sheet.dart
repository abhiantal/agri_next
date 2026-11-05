import 'package:flutter/material.dart';
import 'package:time_chart/notifiations_alarm/tts_service.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Modal bottom sheet allowing users to select and test system-installed TTS voices.
class TtsVoiceSelectorBottomSheet extends StatefulWidget {
  final String? currentVoiceName;
  final double volume;

  const TtsVoiceSelectorBottomSheet({
    super.key,
    this.currentVoiceName,
    this.volume = 0.8,
  });

  /// Opens the TTS Voice Selector bottom sheet and returns the selected voice Map
  /// containing {'name': ..., 'locale': ...}, or null if dismissed.
  static Future<Map<String, String>?> show(
    BuildContext context, {
    String? currentVoiceName,
    double volume = 0.8,
  }) {
    return showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => TtsVoiceSelectorBottomSheet(
        currentVoiceName: currentVoiceName,
        volume: volume,
      ),
    );
  }

  @override
  State<TtsVoiceSelectorBottomSheet> createState() =>
      _TtsVoiceSelectorBottomSheetState();
}

class _TtsVoiceSelectorBottomSheetState
    extends State<TtsVoiceSelectorBottomSheet> {
  final TtsService _tts = TtsService();
  List<Map<String, String>> _voices = [];
  bool _isLoading = true;
  String? _playingVoiceName;

  @override
  void initState() {
    super.initState();
    _loadVoices();
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  Future<void> _loadVoices() async {
    final list = await _tts.getAvailableVoices();
    if (mounted) {
      setState(() {
        _voices = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _togglePreview(String name, String locale) async {
    if (_playingVoiceName == name) {
      await _tts.stop();
      if (mounted) {
        setState(() => _playingVoiceName = null);
      }
      return;
    }

    setState(() => _playingVoiceName = name);
    await _tts.speakText(
      'Hello, this is a sample preview of the selected voice.',
      voiceType: 'custom',
      customVoiceName: name,
      customVoiceLocale: locale,
      volume: widget.volume,
    );

    if (mounted && _playingVoiceName == name) {
      setState(() => _playingVoiceName = null);
    }
  }

  String _formatVoiceDisplayName(String rawName, String rawLocale) {
    final cleanLocale = rawLocale.replaceAll('_', '-').trim();
    final parts = cleanLocale.split('-');
    final langCode = parts.isNotEmpty ? parts[0].toLowerCase() : '';
    final countryCode = parts.length > 1 ? parts[1].toUpperCase() : '';

    const languages = {
      'en': 'English',
      'hi': 'Hindi',
      'es': 'Spanish',
      'fr': 'French',
      'de': 'German',
      'it': 'Italian',
      'ja': 'Japanese',
      'ko': 'Korean',
      'zh': 'Chinese',
      'cmn': 'Chinese (Mandarin)',
      'yue': 'Cantonese',
      'ar': 'Arabic',
      'ru': 'Russian',
      'pt': 'Portuguese',
      'ur': 'Urdu',
      'bn': 'Bengali',
      'pa': 'Punjabi',
      'mr': 'Marathi',
      'gu': 'Gujarati',
      'ta': 'Tamil',
      'te': 'Telugu',
      'kn': 'Kannada',
      'ml': 'Malayalam',
    };

    final langName = languages[langCode] ?? langCode.toUpperCase();
    final countrySuffix = countryCode.isNotEmpty ? ' ($countryCode)' : '';
    final shortName = rawName.replaceAll(
      RegExp(r'^(en-US-|en-IN-|hi-IN-)'),
      '',
    );

    return '$langName$countrySuffix • $shortName';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Select System Voice',
                    subtitle: _voices.isNotEmpty
                        ? '${_voices.length} voices installed on device'
                        : 'Choose any installed TTS voice',
                    icon: Icons.record_voice_over_rounded,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Voice List
                  Expanded(
                    child: _isLoading
                        ? Center(
                            child: CircularProgressIndicator(
                              color: colorScheme.primary,
                            ),
                          )
                        : _voices.isEmpty
                        ? Center(
                            child: Text(
                              'No system voices found',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollController,
                            itemCount: _voices.length,
                            separatorBuilder: (_, _) => Divider(
                              height: 1,
                              color: colorScheme.outlineVariant.withAlpha(
                                (255 * 0.4).toInt(),
                              ),
                            ),
                            itemBuilder: (context, index) {
                              final voice = _voices[index];
                              final rawName = voice['name'] ?? '';
                              final rawLocale = voice['locale'] ?? '';
                              final friendlyName = _formatVoiceDisplayName(
                                rawName,
                                rawLocale,
                              );
                              final isSelected =
                                  widget.currentVoiceName == rawName;
                              final isPlaying = _playingVoiceName == rawName;

                              return ListTile(
                                title: Text(
                                  friendlyName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? colorScheme.primary
                                        : colorScheme.onSurface,
                                  ),
                                ),
                                subtitle: Text(
                                  rawLocale,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: Icon(
                                        isPlaying
                                            ? Icons.stop_circle_rounded
                                            : Icons.volume_up_rounded,
                                        color: isPlaying
                                            ? colorScheme.error
                                            : colorScheme.primary,
                                        size: 22,
                                      ),
                                      onPressed: () =>
                                          _togglePreview(rawName, rawLocale),
                                      tooltip: isPlaying
                                          ? 'Stop Voice Demo'
                                          : 'Play Voice Demo',
                                    ),
                                    if (isSelected)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: Icon(
                                          Icons.check_circle_rounded,
                                          color: colorScheme.primary,
                                        ),
                                      ),
                                  ],
                                ),
                                onTap: () {
                                  Navigator.pop(context, {
                                    'name': rawName,
                                    'locale': rawLocale,
                                  });
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
