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
import 'package:time_chart/features/chats/model/chat_model.dart';
import '../../../providers/chat_provider.dart';
import '../../../repositories/chat_repository.dart';
import '../../../widgets/common/user_avatar_cached.dart';
import '../../../bottom_sheets/member_picker_bottom_sheet.dart';
import 'group_permissions_screen.dart';

class CreateGroupScreen extends StatefulWidget {
  final ChatModel? existingGroup;
  const CreateGroupScreen({super.key, this.existingGroup});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final TextEditingController _groupNameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final List<ContactItem> _selectedMembers = [];
  bool _isCreating = false;
  File? _groupAvatarFile;
  String? _groupAvatarPath;

  String _whoCanSend = 'all';
  String _whoCanAddMembers = 'admins';
  String _whoCanEditInfo = 'admins';
  String _whoCanPin = 'admins';
  bool _allowReactions = true;
  bool _allowReplies = true;
  bool _allowForwarding = true;

  bool get _isEditing => widget.existingGroup != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing && widget.existingGroup != null) {
      _groupNameController.text = widget.existingGroup!.displayName;
      _descriptionController.text = widget.existingGroup!.description ?? '';
      _groupAvatarPath = widget.existingGroup!.avatar;
    }
  }

  @override
  void dispose() {
    _groupNameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickGroupAvatar() async {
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
    setState(() => _groupAvatarFile = result.first.file);
  }

  Future<void> _openMemberPicker() async {
    if (_isEditing) {
      final result = await MemberPickerSheet.show(context);
      if (result != null && result.isNotEmpty && mounted) {
        final provider = context.read<ChatProvider>();
        final res = await provider.addMembers(
          widget.existingGroup!.id,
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
    if (_groupNameController.text.trim().isEmpty) {
      AppSnackbar.error('Group name is required');
      return;
    }

    setState(() => _isCreating = true);
    try {
      final provider = context.read<ChatProvider>();

      String? finalAvatar = _groupAvatarPath;

      if (_isEditing) {
        final chatId = widget.existingGroup!.id;
        final oldAvatar = widget.existingGroup!.avatar;

        if (_groupAvatarFile != null) {
          finalAvatar = await UniversalMediaService().uploadAvatar(
            _groupAvatarFile!,
            groupId: chatId,
          );
        }

        await provider.updateChatInfo(
          chatId: chatId,
          name: _groupNameController.text.trim(),
          description: _descriptionController.text.trim(),
          avatar: finalAvatar,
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

        AppSnackbar.success('Group updated');
        if (mounted) context.pop();
      } else {
        final chatRepo = context.read<ChatRepository>();
        final result = await provider.createGroupChat(
          name: _groupNameController.text.trim(),
          memberUserIds: _selectedMembers.map((m) => m.id).toList(),
          avatar: null,
          description: _descriptionController.text.trim(),
        );
        if (result.success) {
          final newChatId = result.data;
          if (newChatId != null) {
            await chatRepo.updateChatPermissions(
              chatId: newChatId,
              whoCanSend: _whoCanSend,
              whoCanAddMembers: _whoCanAddMembers,
              metadata: {
                'who_can_edit_info': _whoCanEditInfo,
                'who_can_pin': _whoCanPin,
                'allow_reactions': _allowReactions,
                'allow_replies': _allowReplies,
                'allow_forwarding': _allowForwarding,
                'members_can_invite': _whoCanAddMembers == 'all',
              },
            );
            if (_groupAvatarFile != null) {
              finalAvatar = await UniversalMediaService().uploadAvatar(
                _groupAvatarFile!,
                groupId: newChatId,
              );
              if (finalAvatar != null) {
                await provider.updateChatInfo(
                  chatId: newChatId,
                  avatar: finalAvatar,
                );
              }
            }
          }
          AppSnackbar.success('Group created!');
          if (mounted) context.pop();
        } else {
          AppSnackbar.error('Failed to create group');
        }
      }
    } catch (e, s) {
      logE('Failed to create group', error: e, stackTrace: s);
      AppSnackbar.error(
        'Failed to create group',
        description:
            'Could not create group. Please check member settings and try again.',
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
        title: Text(
          _isEditing ? 'Settings' : 'Create Group',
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
                      _buildSectionTitle('Group Details'),
                      const SizedBox(height: 12),
                      _buildTextField(
                        controller: _groupNameController,
                        label: 'Group Name',
                        hint: 'e.g. Project X Team',
                        icon: Icons.groups_rounded,
                      ),
                      const SizedBox(height: 12),
                      _buildTextField(
                        controller: _descriptionController,
                        label: 'Description',
                        hint: 'Goal of this group...',
                        icon: Icons.help_outline_rounded,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 24),
                      _buildSectionTitle('Settings & Security'),
                      const SizedBox(height: 12),
                      _buildCard(
                        child: Column(
                          children: [
                            _buildTile(
                              icon: Icons.shield_outlined,
                              title: 'Permissions',
                              subtitle:
                                  'Control who can send messages and edit info',
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () async {
                                if (_isEditing &&
                                    widget.existingGroup != null) {
                                  await context.pushNamed(
                                    'groupRulesScreen',
                                    pathParameters: {
                                      'groupId': widget.existingGroup!.id,
                                    },
                                  );
                                  return;
                                }
                                final result =
                                    await Navigator.push<
                                      GroupPermissionsResult
                                    >(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => GroupPermissionsScreen(
                                          initialWhoCanSend: _whoCanSend,
                                          initialWhoCanAddMembers:
                                              _whoCanAddMembers,
                                          initialWhoCanEditInfo:
                                              _whoCanEditInfo,
                                          initialWhoCanPin: _whoCanPin,
                                          initialAllowReactions:
                                              _allowReactions,
                                          initialAllowReplies: _allowReplies,
                                          initialAllowForwarding:
                                              _allowForwarding,
                                        ),
                                      ),
                                    );
                                if (result != null && mounted) {
                                  setState(() {
                                    _whoCanSend = result.whoCanSend;
                                    _whoCanAddMembers = result.whoCanAddMembers;
                                    _whoCanEditInfo = result.whoCanEditInfo;
                                    _whoCanPin = result.whoCanPin;
                                    _allowReactions = result.allowReactions;
                                    _allowReplies = result.allowReplies;
                                    _allowForwarding = result.allowForwarding;
                                  });
                                }
                              },
                            ),
                            const Divider(height: 1, indent: 56),
                            _buildTile(
                              icon: Icons.person_add_alt_1_rounded,
                              title: _isEditing
                                  ? 'Manage Members'
                                  : 'Add Members',
                              subtitle: _selectedMembers.isEmpty
                                  ? 'Invite friends to this group'
                                  : '${_selectedMembers.length} active selections',
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: _openMemberPicker,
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
                      const SizedBox(height: 20),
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
                    _isEditing ? 'Save Changes' : 'Create Group',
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
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: GestureDetector(
          onTap: _pickGroupAvatar,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                  border: Border.all(color: colorScheme.surface, width: 4),
                ),
                child: _groupAvatarFile != null
                    ? ClipOval(
                        child: Image.file(_groupAvatarFile!, fit: BoxFit.cover),
                      )
                    : _groupAvatarPath != null
                    ? UserAvatarCached(
                        imageUrl: _groupAvatarPath,
                        name: _groupNameController.text,
                        size: 112,
                      )
                    : Icon(
                        Icons.groups_rounded,
                        size: 48,
                        color: colorScheme.onSurfaceVariant,
                      ),
              ),
              Positioned(
                bottom: 4,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: colorScheme.surface, width: 3),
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
