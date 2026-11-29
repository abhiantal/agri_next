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
import '../../../widgets/common/user_avatar_cached.dart';
import '../../../bottom_sheets/member_picker_bottom_sheet.dart';

/// Category metadata for broadcast channels
class BroadcastCategoryItem {
  final String name;
  final IconData icon;

  const BroadcastCategoryItem({required this.name, required this.icon});
}

/// Screen allowing creators, leaders, and educators to launch a modern 1-to-many Broadcast Channel.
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

  final List<BroadcastCategoryItem> _categories = const [
    BroadcastCategoryItem(name: 'Announcements', icon: Icons.campaign_outlined),
    BroadcastCategoryItem(name: 'Study Squad', icon: Icons.school_outlined),
    BroadcastCategoryItem(name: 'Tech & AI', icon: Icons.smart_toy_outlined),
    BroadcastCategoryItem(
      name: 'Creator Hub',
      icon: Icons.auto_awesome_outlined,
    ),
    BroadcastCategoryItem(name: 'Podcasts', icon: Icons.mic_none_outlined),
    BroadcastCategoryItem(name: 'Productivity', icon: Icons.bolt_outlined),
    BroadcastCategoryItem(name: 'Fitness', icon: Icons.fitness_center_outlined),
    BroadcastCategoryItem(
      name: 'Career & Biz',
      icon: Icons.work_outline_rounded,
    ),
  ];
  late BroadcastCategoryItem _selectedCategory;

  ChatVisibility _visibility = ChatVisibility.public;
  bool _allowReactions = true;
  bool _allowComments = false;
  bool _isCreating = false;
  bool _hasManuallyEditedHandle = false;

  File? _avatarFile;
  final List<ContactItem> _selectedMembers = [];

  @override
  void initState() {
    super.initState();
    _selectedCategory = _categories.first;
    _nameController.addListener(_onNameChanged);
  }

  @override
  void dispose() {
    _nameController.removeListener(_onNameChanged);
    _nameController.dispose();
    _handleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _onNameChanged() {
    if (!_hasManuallyEditedHandle) {
      final slug = _nameController.text
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9_]'), '_')
          .replaceAll(RegExp(r'_+'), '_');
      if (slug.isNotEmpty) {
        _handleController.text = slug;
      }
    }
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
          HapticFeedback.mediumImpact();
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

  Future<void> _openMemberPicker() async {
    final result = await MemberPickerSheet.show(
      context,
      initialSelectedIds: _selectedMembers.map((m) => m.id).toList(),
    );
    if (result != null && mounted) {
      HapticFeedback.lightImpact();
      setState(() {
        _selectedMembers.clear();
        _selectedMembers.addAll(result);
      });
    }
  }

  Future<void> _createChannel() async {
    final name = _nameController.text.trim();
    String handle = _handleController.text.trim();

    if (name.isEmpty) {
      AppSnackbar.warning('Please enter a channel name');
      return;
    }
    if (handle.isEmpty) {
      AppSnackbar.warning('Please enter a channel handle');
      return;
    }

    if (!handle.startsWith('@')) {
      handle = '@$handle';
    }

    setState(() => _isCreating = true);

    try {
      final provider = context.read<ChatProvider>();
      String? uploadedAvatarUrl;

      // 1. Create channel in database
      final result = await provider.createBroadcastChannel(
        name: name,
        handle: handle,
        description: _descriptionController.text.trim(),
        category: _selectedCategory.name,
        visibility: _visibility,
      );

      if (result.success && result.data != null) {
        final chatId = result.data!;

        await provider.updateChatMetadata(chatId, {
          'allow_reactions': _allowReactions,
          'allow_comments': _allowComments,
        });

        // 2. Upload avatar if selected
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

        // 3. Add initial subscribers if any were selected
        if (_selectedMembers.isNotEmpty) {
          await provider.addMembers(
            chatId,
            _selectedMembers.map((m) => m.id).toList(),
          );
        }

        HapticFeedback.heavyImpact();
        AppSnackbar.success('Broadcast channel launched successfully! 🎉');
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
        'An unexpected error occurred while launching the channel.',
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
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'New Broadcast Channel',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
        ),
        centerTitle: true,
        backgroundColor: colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(context),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Notice info banner
                      _buildNoticeBanner(context),
                      const SizedBox(height: 20),

                      // Section 1: Channel Details
                      _buildSectionTitle('Channel Details'),
                      const SizedBox(height: 12),
                      _buildTextField(
                        controller: _nameController,
                        label: 'Channel Name',
                        hint: 'e.g. Daily Tech Radar, Stanford Squad Hub',
                        icon: Icons.campaign_rounded,
                      ),
                      const SizedBox(height: 12),
                      _buildTextField(
                        controller: _handleController,
                        label: 'Channel Handle',
                        hint: 'e.g. daily_tech_radar',
                        icon: Icons.alternate_email_rounded,
                        onChanged: (_) => _hasManuallyEditedHandle = true,
                      ),
                      const SizedBox(height: 12),
                      _buildTextField(
                        controller: _descriptionController,
                        label: 'Description (Optional)',
                        hint:
                            'What kind of updates and podcasts will subscribers get?',
                        icon: Icons.description_outlined,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 22),

                      // Section 2: Category Selector
                      _buildSectionTitle('Channel Category'),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _categories.map((cat) {
                          final isSelected = _selectedCategory.name == cat.name;
                          return ChoiceChip(
                            avatar: Icon(
                              cat.icon,
                              size: 16,
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                            label: Text(cat.name),
                            selected: isSelected,
                            selectedColor: colorScheme.primary.withValues(
                              alpha: 0.18,
                            ),
                            backgroundColor: colorScheme.surfaceContainerLow,
                            side: BorderSide(
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.outlineVariant,
                            ),
                            labelStyle: TextStyle(
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              fontSize: 13,
                            ),
                            onSelected: (selected) {
                              if (selected) {
                                HapticFeedback.selectionClick();
                                setState(() => _selectedCategory = cat);
                              }
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 24),

                      // Section 3: Settings & Privacy
                      _buildSectionTitle('Settings & Privacy'),
                      const SizedBox(height: 12),
                      _buildCard(
                        child: Column(
                          children: [
                            // Visibility Tile
                            _buildTile(
                              icon: _visibility == ChatVisibility.public
                                  ? Icons.public_rounded
                                  : Icons.lock_outline_rounded,
                              title: _visibility == ChatVisibility.public
                                  ? 'Public Channel'
                                  : 'Private Broadcast',
                              subtitle: _visibility == ChatVisibility.public
                                  ? 'Anyone can search, discover, and join'
                                  : 'Only invited users or members with link can join',
                              trailing: Switch.adaptive(
                                value: _visibility == ChatVisibility.public,
                                onChanged: (isPub) {
                                  setState(() {
                                    _visibility = isPub
                                        ? ChatVisibility.public
                                        : ChatVisibility.private;
                                  });
                                },
                              ),
                              onTap: () {
                                setState(() {
                                  _visibility =
                                      _visibility == ChatVisibility.public
                                      ? ChatVisibility.private
                                      : ChatVisibility.public;
                                });
                              },
                            ),
                            const Divider(height: 1, indent: 56),

                            // Emoji Reactions Toggle
                            _buildTile(
                              icon: Icons.add_reaction_outlined,
                              title: 'Subscriber Reactions',
                              subtitle:
                                  'Allow audience to react to posts with emojis',
                              trailing: Switch.adaptive(
                                value: _allowReactions,
                                onChanged: (val) =>
                                    setState(() => _allowReactions = val),
                              ),
                              onTap: () => setState(
                                () => _allowReactions = !_allowReactions,
                              ),
                            ),
                            const Divider(height: 1, indent: 56),

                            // Audience Comments Toggle
                            _buildTile(
                              icon: Icons.forum_outlined,
                              title: 'Discussion Comments',
                              subtitle:
                                  'Allow thread replies & questions from subscribers',
                              trailing: Switch.adaptive(
                                value: _allowComments,
                                onChanged: (val) =>
                                    setState(() => _allowComments = val),
                              ),
                              onTap: () => setState(
                                () => _allowComments = !_allowComments,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Section 4: Initial Audience / Subscribers
                      _buildSectionTitle('Initial Subscribers (Optional)'),
                      const SizedBox(height: 12),
                      _buildCard(
                        child: _buildTile(
                          icon: Icons.person_add_alt_1_rounded,
                          title: 'Invite Initial Subscribers',
                          subtitle: _selectedMembers.isEmpty
                              ? 'Add contacts or squad peers right away'
                              : '${_selectedMembers.length} subscribers selected',
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _openMemberPicker,
                        ),
                      ),

                      // Selected Members Carousel
                      if (_selectedMembers.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 94,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _selectedMembers.length,
                            itemBuilder: (context, index) {
                              final member = _selectedMembers[index];
                              return Padding(
                                padding: const EdgeInsets.only(right: 14),
                                child: Column(
                                  children: [
                                    Stack(
                                      children: [
                                        UserAvatarCached(
                                          imageUrl: member.avatar,
                                          name: member.name,
                                          size: 56,
                                        ),
                                        Positioned(
                                          top: -2,
                                          right: -2,
                                          child: GestureDetector(
                                            onTap: () {
                                              HapticFeedback.lightImpact();
                                              setState(
                                                () => _selectedMembers.removeAt(
                                                  index,
                                                ),
                                              );
                                            },
                                            child: Container(
                                              padding: const EdgeInsets.all(2),
                                              decoration: BoxDecoration(
                                                color: colorScheme.error,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: colorScheme.surface,
                                                  width: 2,
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.close_rounded,
                                                size: 12,
                                                color: colorScheme.onError,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    SizedBox(
                                      width: 58,
                                      child: Text(
                                        member.name.split(' ').first,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],

                      const SizedBox(height: 24),

                      // Section 5: Live Broadcast Preview Card
                      _buildSectionTitle('Subscriber Preview'),
                      const SizedBox(height: 12),
                      _buildPreviewCard(context),

                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FilledButton.icon(
            onPressed: _isCreating ? null : _createChannel,
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
            ),
            icon: _isCreating
                ? const SizedBox.shrink()
                : const Icon(Icons.rocket_launch_rounded, size: 20),
            label: _isCreating
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: FuturisticLoadingIndicator(
                      radius: 10,
                      strokeWidth: 2,
                    ),
                  )
                : const Text(
                    'Launch Broadcast Channel',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoticeBanner(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.campaign_rounded,
              color: colorScheme.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '1-to-Many Announcement Hub',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Only creators & admins broadcast messages. Subscribers stay informed with zero discussion clutter.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final name = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : 'Your Broadcast Channel';
    final handle = _handleController.text.trim().isNotEmpty
        ? (_handleController.text.trim().startsWith('@')
              ? _handleController.text.trim()
              : '@${_handleController.text.trim()}')
        : '@your_channel';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorScheme.primary.withValues(alpha: 0.15),
              image: _avatarFile != null
                  ? DecorationImage(
                      image: FileImage(_avatarFile!),
                      fit: BoxFit.cover,
                    )
                  : null,
            ),
            child: _avatarFile == null
                ? Icon(
                    Icons.campaign_rounded,
                    color: colorScheme.primary,
                    size: 24,
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.verified_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '$handle • ${_selectedCategory.name}',
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Broadcast',
              style: TextStyle(
                color: colorScheme.primary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: Theme.of(context).colorScheme.primary,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.hardEdge,
      child: child,
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
  }) {
    if (maxLines > 1) {
      return CustomTextField.multiline(
        controller: controller,
        label: label,
        hint: hint,
        prefixIcon: icon,
        maxLines: maxLines,
      );
    }
    return CustomTextField(
      controller: controller,
      label: label,
      hint: hint,
      prefixIcon: icon,
      maxLines: 1,
      onChanged: onChanged,
    );
  }

  Widget _buildTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget trailing,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
        trailing: trailing,
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 12),
        child: GestureDetector(
          onTap: _pickAvatar,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colorScheme.primary.withValues(alpha: 0.2),
                      colorScheme.tertiary.withValues(alpha: 0.2),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(color: colorScheme.surface, width: 4),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.15),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: _avatarFile != null
                    ? ClipOval(
                        child: Image.file(_avatarFile!, fit: BoxFit.cover),
                      )
                    : Icon(
                        Icons.campaign_rounded,
                        size: 46,
                        color: colorScheme.primary,
                      ),
              ),
              Positioned(
                bottom: 2,
                right: 2,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: colorScheme.surface, width: 2.5),
                  ),
                  child: Icon(
                    Icons.camera_alt_rounded,
                    size: 16,
                    color: colorScheme.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
