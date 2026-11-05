import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/media_utility/gallery_picker_screen.dart';
import 'package:time_chart/media_utility/media_asset_model.dart';
import '../../../../../widgets/app_snackbar.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import '../../../providers/chat_provider.dart';
import '../../../widgets/common/user_avatar_cached.dart';
import '../../../../personal/category_model/providers/category_provider.dart';
import '../../../../personal/category_model/models/category_model.dart'
    as cat_model;
import '../../../../personal/category_model/widgets/category_picker_popup.dart';
import 'community_permissions_screen.dart';
import '../../../bottom_sheets/member_picker_bottom_sheet.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

class CreateCommunityScreen extends StatefulWidget {
  final ChatModel? existingCommunity;
  const CreateCommunityScreen({super.key, this.existingCommunity});

  @override
  State<CreateCommunityScreen> createState() => _CreateCommunityScreenState();
}

class _CreateCommunityScreenState extends State<CreateCommunityScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  cat_model.Category? _selectedCategory;

  bool _isCreating = false;
  ChatVisibility _visibility = ChatVisibility.public;
  final List<ContactItem> _selectedMembers = [];

  File? _avatarFile;
  String? _avatarPath;
  File? _bannerFile;
  String? _bannerPath;

  // Permissions & Rules State
  bool _requireApproval = false;
  bool _membersCanInvite = true;
  bool _adminsOnlyPost = false;
  List<String> _rules = [];

  bool get _isEditing => widget.existingCommunity != null;

  @override
  void initState() {
    super.initState();

    if (_isEditing && widget.existingCommunity != null) {
      final chat = widget.existingCommunity!;
      _nameController.text = chat.displayName;
      _descriptionController.text = chat.description ?? '';
      _avatarPath = chat.avatar;
      _bannerPath = chat.banner;
      _requireApproval = chat.metadata['require_approval'] == true;
      _membersCanInvite = chat.metadata['members_can_invite'] ?? true;
      _adminsOnlyPost = chat.metadata['admins_only_post'] ?? false;
      _visibility = chat.visibility;
      _rules = List<String>.from(chat.metadata['rules'] ?? []);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context
          .read<CategoryProvider>()
          .loadCategoriesByType(cat_model.CategoryForType.community)
          .then((_) {
            if (mounted) {
              final categories = context
                  .read<CategoryProvider>()
                  .getCategoriesByType(cat_model.CategoryForType.community);
              if (_isEditing) {
                final catId = widget.existingCommunity?.metadata['category_id']
                    ?.toString();
                setState(() {
                  _selectedCategory = categories
                      .cast<cat_model.Category?>()
                      .firstWhere((c) => c?.id == catId, orElse: () => null);
                });
              }
            }
          });
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required bool isBanner}) async {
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
    if (result == null || result.isEmpty) return;

    HapticFeedback.mediumImpact();
    setState(() {
      if (isBanner) {
        _bannerFile = result.first.file;
      } else {
        _avatarFile = result.first.file;
      }
    });
  }

  Future<void> _showCategoryPicker() async {
    final result = await CategoryPickerPopup.show(
      context: context,
      categoryFor: cat_model.CategoryForType.community,
    );

    if (result != null && mounted) {
      setState(() {
        _selectedCategory = result.category;
      });
    }
  }

  Future<void> _openPermissionsScreen() async {
    if (_isEditing) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CommunityPermissionsScreen(
            communityId: widget.existingCommunity!.id,
          ),
        ),
      );
      // If returning, we can re-fetch or assume changes are saved
    } else {
      final result = await Navigator.push<CommunityPermissionsResult>(
        context,
        MaterialPageRoute(
          builder: (_) => CommunityPermissionsScreen(
            initialRequireApproval: _requireApproval,
            initialMembersCanInvite: _membersCanInvite,
            initialAdminsOnlyPost: _adminsOnlyPost,
            initialRules: _rules,
          ),
        ),
      );

      if (result != null && mounted) {
        setState(() {
          _requireApproval = result.requireApproval;
          _membersCanInvite = result.membersCanInvite;
          _adminsOnlyPost = result.adminsOnlyPost;
          _rules = result.rules;
        });
      }
    }
  }

  Future<void> _openAddMembersScreen() async {
    if (_isEditing) {
      final result = await MemberPickerSheet.show(context);
      if (result != null && result.isNotEmpty && mounted) {
        final provider = context.read<ChatProvider>();
        final res = await provider.addMembers(
          widget.existingCommunity!.id,
          result.map((m) => m.id).toList(),
        );
        if (res.success && mounted) {
          AppSnackbar.success('${result.length} members added');
        } else if (mounted) {
          AppSnackbar.error(res.error ?? 'Failed to add members');
        }
      }
      return;
    }

    final result = await MemberPickerSheet.show(
      context,
      initialSelectedIds: _selectedMembers.map((m) => m.id).toList(),
    );
    if (result != null && mounted) {
      setState(() {
        _selectedMembers.clear();
        _selectedMembers.addAll(result);
      });
    }
  }

  Future<void> _handleSave() async {
    if (_nameController.text.trim().isEmpty) {
      AppSnackbar.error('Community name is required');
      return;
    }
    if (_selectedCategory == null) {
      AppSnackbar.error('Please select a category');
      return;
    }

    setState(() => _isCreating = true);
    try {
      final provider = context.read<ChatProvider>();

      String? finalAvatar = _avatarPath;
      String? finalBanner = _bannerPath;

      if (_isEditing) {
        final chatId = widget.existingCommunity!.id;
        final oldAvatar = widget.existingCommunity!.avatar;
        final oldBanner = widget.existingCommunity!.banner;

        if (_avatarFile != null && _avatarPath == null) {
          finalAvatar = await UniversalMediaService().uploadAvatar(
            _avatarFile!,
            communityId: chatId,
          );
        }
        if (_bannerFile != null && _bannerPath == null) {
          finalBanner = await UniversalMediaService().uploadCommunityBackground(
            _bannerFile!,
            communityId: chatId,
          );
        }

        await provider.updateChatInfo(
          chatId: chatId,
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          avatar: finalAvatar,
          banner: finalBanner,
          visibility: _visibility,
        );

        // Delete old avatar if it was changed and was a Supabase URL
        if (finalAvatar != null &&
            finalAvatar != oldAvatar &&
            oldAvatar != null &&
            oldAvatar.startsWith('http')) {
          UniversalMediaService().deleteSingle(
            mediaUrl: oldAvatar,
            bucket: MediaBucket.userAvatars,
          );
        }
        // Delete old banner if it was changed and was a Supabase URL
        if (finalBanner != null &&
            finalBanner != oldBanner &&
            oldBanner != null &&
            oldBanner.startsWith('http')) {
          UniversalMediaService().deleteSingle(
            mediaUrl: oldBanner,
            bucket: MediaBucket.userAvatars,
          );
        }

        final meta = Map<String, dynamic>.from(
          widget.existingCommunity!.metadata,
        );
        // Note: permissions are already saved in the permissions screen if editing, but we save basic metadata here
        meta['category_id'] = _selectedCategory?.id;
        meta['category_name'] = _selectedCategory?.categoryType;
        await provider.updateChatMetadata(widget.existingCommunity!.id, meta);

        AppSnackbar.success('Community updated');
        if (mounted) context.pop();
      } else {
        final result = await provider.createCommunityChat(
          name: _nameController.text.trim(),
          categoryId: _selectedCategory!.id,
          avatar: null,
          banner: null,
          description: _descriptionController.text.trim(),
          requireApproval: _requireApproval,
          rules: _rules,
          visibility: _visibility,
        );
        if (result.success) {
          // Additional metadata for new community
          final newChatId = result.data;
          if (newChatId != null) {
            if (_avatarFile != null) {
              finalAvatar = await UniversalMediaService().uploadAvatar(
                _avatarFile!,
                communityId: newChatId,
              );
            }
            if (_bannerFile != null) {
              finalBanner = await UniversalMediaService()
                  .uploadCommunityBackground(
                    _bannerFile!,
                    communityId: newChatId,
                  );
            }
            if (finalAvatar != null || finalBanner != null) {
              await provider.updateChatInfo(
                chatId: newChatId,
                avatar: finalAvatar,
                banner: finalBanner,
              );
            }

            final chat = await provider.getChatById(newChatId);
            if (chat != null) {
              final meta = Map<String, dynamic>.from(chat.metadata);
              meta['members_can_invite'] = _membersCanInvite;
              meta['admins_only_post'] = _adminsOnlyPost;
              await provider.updateChatMetadata(newChatId, meta);
            }
            if (_selectedMembers.isNotEmpty) {
              await provider.addMembers(
                newChatId,
                _selectedMembers.map((m) => m.id).toList(),
              );
            }
          }
          AppSnackbar.success('Community created!');
          if (mounted) context.pop();
        } else {
          AppSnackbar.error('Failed to create community');
        }
      }
    } catch (e) {
      logE('Failed to create community', error: e);
      AppSnackbar.error('Unable to create community. Please try again.');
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
        title: Text(
          _isEditing ? 'Settings' : 'Create Community',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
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
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSectionTitle('Identity'),
                      const SizedBox(height: 12),
                      _buildTextField(
                        controller: _nameController,
                        label: 'Community Name',
                        hint: 'e.g. Flutter Enthusiasts',
                        icon: Icons.group_rounded,
                      ),
                      const SizedBox(height: 12),
                      _buildTextField(
                        controller: _descriptionController,
                        label: 'About Community',
                        hint: 'Describe your community\'s mission...',
                        icon: Icons.info_outline_rounded,
                        maxLines: 4,
                      ),
                      const SizedBox(height: 24),
                      _buildSectionTitle('Discovery & Standards'),
                      const SizedBox(height: 12),
                      _buildCard(
                        child: _buildTile(
                          icon: Icons.category_rounded,
                          title: 'Category',
                          subtitle:
                              _selectedCategory?.categoryType ??
                              'What is this community about?',
                          trailing: _selectedCategory != null
                              ? Text(
                                  _selectedCategory!.icon,
                                  style: const TextStyle(fontSize: 22),
                                )
                              : const Icon(Icons.chevron_right_rounded),
                          onTap: _showCategoryPicker,
                        ),
                      ),
                      const SizedBox(height: 24),
                      _buildSectionTitle('Privacy & Access'),
                      const SizedBox(height: 12),
                      _buildCard(
                        child: Column(
                          children: [
                            _buildTile(
                              icon: _visibility == ChatVisibility.public
                                  ? Icons.public_rounded
                                  : Icons.lock_person_rounded,
                              title: 'Private Community',
                              subtitle: _visibility == ChatVisibility.public
                                  ? 'Anyone can find and see this'
                                  : 'Hidden from discovery, invite only',
                              trailing: Switch(
                                value: _visibility == ChatVisibility.private,
                                onChanged: (v) {
                                  setState(() {
                                    _visibility = v
                                        ? ChatVisibility.private
                                        : ChatVisibility.public;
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
                            _buildTile(
                              icon: Icons.shield_outlined,
                              title: 'Security, Rules & Permissions',
                              subtitle: _isEditing
                                  ? 'Manage admin approval, rules, and invites'
                                  : '${_rules.length} Rules • ${_requireApproval ? "Approval Req" : "Open Join"}',
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: _openPermissionsScreen,
                            ),
                            const Divider(height: 1, indent: 56),
                            _buildTile(
                              icon: Icons.person_add_alt_1_rounded,
                              title: _isEditing
                                  ? 'Manage Members'
                                  : 'Add Members',
                              subtitle: _selectedMembers.isEmpty
                                  ? 'Invite or add members to community'
                                  : '${_selectedMembers.length} active selections',
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: _openAddMembersScreen,
                            ),
                          ],
                        ),
                      ),
                      if (_selectedMembers.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _buildSectionTitle('Selected Participants'),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 100,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _selectedMembers.length,
                            itemBuilder: (context, index) {
                              final member = _selectedMembers[index];
                              return Padding(
                                padding: const EdgeInsets.only(right: 16),
                                child: Column(
                                  children: [
                                    Stack(
                                      children: [
                                        UserAvatarCached(
                                          imageUrl: member.avatar,
                                          name: member.name,
                                          size: 60,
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
                                    const SizedBox(height: 6),
                                    SizedBox(
                                      width: 60,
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
                      const SizedBox(height: 20), // Reduced bottom padding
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
          padding: const EdgeInsets.all(16.0),
          child: FilledButton(
            onPressed: _isCreating ? null : _handleSave,
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isCreating
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: FuturisticLoadingIndicator(
                      radius: 9,
                      strokeWidth: 2,
                    ),
                  )
                : Text(
                    _isEditing ? 'Save Changes' : 'Create Community',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 14,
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
        borderRadius: BorderRadius.circular(12),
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
        leading: Icon(
          icon,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: trailing,
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: 240,
      width: size.width,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Banner
          GestureDetector(
            onTap: () => _pickImage(isBanner: true),
            child: Container(
              height: 180,
              width: size.width,
              color: colorScheme.surfaceContainerHighest,
              child: _bannerFile != null
                  ? Image.file(_bannerFile!, fit: BoxFit.cover)
                  : _bannerPath != null
                  ? Image.network(
                      _bannerPath!,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Center(
                        child: Icon(
                          Icons.broken_image_rounded,
                          size: 40,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_rounded,
                          size: 40,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Add Cover Photo',
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
            ),
          ),

          // Avatar
          Positioned(
            left: 24,
            bottom: 0,
            child: GestureDetector(
              onTap: () => _pickImage(isBanner: false),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh,
                      shape: BoxShape.circle,
                      border: Border.all(color: colorScheme.surface, width: 4),
                    ),
                    child: _avatarFile != null
                        ? ClipOval(
                            child: Image.file(_avatarFile!, fit: BoxFit.cover),
                          )
                        : _avatarPath != null
                        ? UserAvatarCached(
                            imageUrl: _avatarPath,
                            name: _nameController.text,
                            size: 92,
                          )
                        : Icon(
                            Icons.add_a_photo_rounded,
                            size: 36,
                            color: colorScheme.onSurfaceVariant,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
