import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_manager/photo_manager.dart';
import '../../../../../media_utility/gallery_picker_screen.dart';
import '../../../../../media_utility/media_asset_model.dart';
import '../../../../../media_utility/universal_media_service.dart';
import '../../../../../widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../../../../../widgets/custom_text_field.dart';
import '../../../providers/chat_provider.dart';
import '../../../model/chat_model.dart';

/// Screen allowing creators, leaders, and educators to launch a 1-to-many Broadcast Channel.
class CreateBroadcastChannelScreen extends StatefulWidget {
  const CreateBroadcastChannelScreen({super.key});

  @override
  State<CreateBroadcastChannelScreen> createState() =>
      _CreateBroadcastChannelScreenState();
}

class _CreateBroadcastChannelScreenState
    extends State<CreateBroadcastChannelScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _handleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  final List<String> _categories = [
    'Announcements',
    'Study Squad',
    'Creator Hub',
    'Tech & AI',
    'Podcasts',
    'Fitness',
    'Productivity',
  ];
  late String _selectedCategory;

  bool _isCreating = false;
  File? _avatarFile;

  @override
  void initState() {
    super.initState();
    _selectedCategory = _categories.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _handleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    try {
      final result = await Navigator.push<List<MediaAssetModel>>(
        context,
        MaterialPageRoute(
          builder: (context) => const GalleryPickerScreen(
            allowMultiple: false,
            maxSelection: 1,
            allowedTypes: [AssetType.image],
          ),
        ),
      );

      if (result != null && result.isNotEmpty) {
        final file = result.first.file;
        if (mounted) {
          setState(() {
            _avatarFile = file;
          });
        }
      }
    } catch (e) {
      logE('Error picking channel avatar', error: e);
      AppSnackbar.error('Could not select image. Please try again.');
    }
  }

  Future<void> _createChannel() async {
    final name = _nameController.text.trim();
    final handle = _handleController.text.trim();

    if (name.isEmpty) {
      AppSnackbar.warning('Please enter a channel name');
      return;
    }
    if (handle.isEmpty) {
      AppSnackbar.warning('Please enter a channel handle');
      return;
    }

    setState(() => _isCreating = true);

    try {
      final provider = context.read<ChatProvider>();
      String? uploadedAvatarUrl;

      // Create channel in database
      final result = await provider.createBroadcastChannel(
        name: name,
        handle: handle,
        description: _descriptionController.text.trim(),
        category: _selectedCategory,
        visibility: ChatVisibility.public,
      );

      if (result.success && result.data != null) {
        final chatId = result.data!;

        // Upload avatar if chosen
        if (_avatarFile != null) {
          uploadedAvatarUrl = await UniversalMediaService().uploadAvatar(
            _avatarFile!,
            groupId: chatId,
          );
          if (uploadedAvatarUrl != null) {
            await provider.updateChatInfo(
              chatId: chatId,
              avatar: uploadedAvatarUrl,
            );
          }
        }

        HapticFeedback.mediumImpact();
        AppSnackbar.success('Broadcast channel created!');
        if (mounted) {
          context.pop();
        }
      } else {
        AppSnackbar.error(
          result.errorMessage ?? 'Failed to create broadcast channel',
        );
      }
    } catch (e, s) {
      logE('Failed to create broadcast channel', error: e, stackTrace: s);
      AppSnackbar.error(
        'An unexpected error occurred while creating the channel.',
      );
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Broadcast Channel'),
        centerTitle: false,
        actions: [
          TextButton(
            onPressed: _isCreating ? null : _createChannel,
            child: _isCreating
                ? const FuturisticLoadingIndicator(radius: 10)
                : Text(
                    'Create',
                    style: TextStyle(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Avatar & Info Header
            Center(
              child: GestureDetector(
                onTap: _pickAvatar,
                child: Stack(
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            colorScheme.primaryContainer,
                            colorScheme.tertiaryContainer,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        image: _avatarFile != null
                            ? DecorationImage(
                                image: FileImage(_avatarFile!),
                                fit: BoxFit.cover,
                              )
                            : null,
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.5),
                          width: 2,
                        ),
                      ),
                      child: _avatarFile == null
                          ? Icon(
                              Icons.campaign_rounded,
                              size: 42,
                              color: colorScheme.primary,
                            )
                          : null,
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.camera_alt,
                          size: 16,
                          color: colorScheme.onPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Channel Icon',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Notice Box
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Broadcast channels are 1-to-many feeds. Subscribers receive your announcements, voice podcasts, and polls in real-time without cluttering discussions.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Channel Name
            Text(
              'Channel Name',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            CustomTextField(
              controller: _nameController,
              hint: 'e.g. Daily Tech Radar, Stanford Squad Hub',
              prefixIcon: Icons.title_rounded,
            ),
            const SizedBox(height: 18),

            // Channel Handle
            Text(
              'Channel Handle',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            CustomTextField(
              controller: _handleController,
              hint: 'e.g. daily_tech_radar',
              prefixIcon: Icons.alternate_email_rounded,
            ),
            const SizedBox(height: 18),

            // Category Picker
            Text(
              'Category',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _categories.map((cat) {
                final isSelected = _selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: isSelected,
                  selectedColor: colorScheme.primary.withValues(alpha: 0.2),
                  backgroundColor: colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.3),
                  labelStyle: TextStyle(
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => _selectedCategory = cat);
                    }
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Description
            Text(
              'Description (Optional)',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            CustomTextField(
              controller: _descriptionController,
              hint: 'Describe what subscribers can expect from this channel...',
              maxLines: 3,
              prefixIcon: Icons.description_outlined,
            ),
            const SizedBox(height: 36),

            // Create Button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _isCreating ? null : _createChannel,
                icon: const Icon(Icons.campaign_rounded),
                label: _isCreating
                    ? const FuturisticLoadingIndicator(radius: 10)
                    : const Text(
                        'Launch Channel',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
