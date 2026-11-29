import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/logger.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../../../providers/chat_provider.dart';
import '../../../repositories/chat_repository.dart';
import '../../../model/chat_model.dart';

class GroupPermissionsResult {
  final String whoCanSend;
  final String whoCanAddMembers;
  final String whoCanEditInfo;
  final String whoCanPin;
  final bool allowReactions;
  final bool allowReplies;
  final bool allowForwarding;

  GroupPermissionsResult({
    required this.whoCanSend,
    required this.whoCanAddMembers,
    required this.whoCanEditInfo,
    required this.whoCanPin,
    required this.allowReactions,
    required this.allowReplies,
    required this.allowForwarding,
  });
}

class GroupPermissionsScreen extends StatefulWidget {
  final String? groupId;
  final String initialWhoCanSend;
  final String initialWhoCanAddMembers;
  final String initialWhoCanEditInfo;
  final String initialWhoCanPin;
  final bool initialAllowReactions;
  final bool initialAllowReplies;
  final bool initialAllowForwarding;

  const GroupPermissionsScreen({
    super.key,
    this.groupId,
    this.initialWhoCanSend = 'all',
    this.initialWhoCanAddMembers = 'admins',
    this.initialWhoCanEditInfo = 'admins',
    this.initialWhoCanPin = 'admins',
    this.initialAllowReactions = true,
    this.initialAllowReplies = true,
    this.initialAllowForwarding = true,
  });

  @override
  State<GroupPermissionsScreen> createState() => _GroupPermissionsScreenState();
}

class _GroupPermissionsScreenState extends State<GroupPermissionsScreen> {
  bool _isLoading = false;
  bool _isSaving = false;
  bool _isAdmin = true;
  ChatModel? _group;

  late String _whoCanSend;
  late String _whoCanAddMembers;
  late String _whoCanEditInfo;
  late String _whoCanPin;
  late bool _allowReactions;
  late bool _allowReplies;
  late bool _allowForwarding;

  final List<Map<String, String>> _permissionOptions = [
    {'value': 'all', 'label': 'All members'},
    {'value': 'admins', 'label': 'Admins only'},
    {'value': 'owner', 'label': 'Owner only'},
  ];

  @override
  void initState() {
    super.initState();
    _whoCanSend = widget.initialWhoCanSend;
    _whoCanAddMembers = widget.initialWhoCanAddMembers;
    _whoCanEditInfo = widget.initialWhoCanEditInfo;
    _whoCanPin = widget.initialWhoCanPin;
    _allowReactions = widget.initialAllowReactions;
    _allowReplies = widget.initialAllowReplies;
    _allowForwarding = widget.initialAllowForwarding;

    if (widget.groupId != null) {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final chatProvider = context.read<ChatProvider>();
      final chatRepo = context.read<ChatRepository>();
      final group = await chatProvider.getChatById(widget.groupId!);
      final isAdmin = await chatRepo.isCurrentUserAdmin(widget.groupId!);

      if (mounted && group != null) {
        setState(() {
          _group = group;
          _isAdmin = isAdmin;
          _whoCanSend = group.whoCanSend.name;
          _whoCanAddMembers = group.whoCanAddMembers.name;
          _whoCanEditInfo = group.metadata['who_can_edit_info'] ?? 'admins';
          _whoCanPin = group.metadata['who_can_pin'] ?? 'admins';
          _allowReactions = group.metadata['allow_reactions'] ?? true;
          _allowReplies = group.metadata['allow_replies'] ?? true;
          _allowForwarding = group.metadata['allow_forwarding'] ?? true;
        });
      }
    } catch (e, st) {
      logE('GroupPermissionsScreen.loadData error', error: e, stackTrace: st);
      if (mounted) {
        AppSnackbar.error('Could not load group permissions.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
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
          'Group Permissions',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        centerTitle: true,
        backgroundColor: colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 1,
        actions: [
          if (_isAdmin)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _isSaving
                  ? const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: FuturisticLoadingIndicator(
                          radius: 9,
                          strokeWidth: 2,
                        ),
                      ),
                    )
                  : TextButton(
                      onPressed: _savePermissions,
                      child: const Text(
                        'Save',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: FuturisticLoadingIndicator())
          : ListView(
              padding: const EdgeInsets.all(16.0),
              physics: const BouncingScrollPhysics(),
              children: [
                if (!_isAdmin) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.lock_rounded, color: Colors.amber, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Read-Only View: Only Group Admins can modify permissions and settings.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.amber,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                _buildSectionTitle('Message & Member Access'),
                const SizedBox(height: 12),
                _buildCard(
                  child: Column(
                    children: [
                      _buildPermissionPicker(
                        'Who can send messages',
                        _whoCanSend,
                        _isAdmin
                            ? (val) => setState(() => _whoCanSend = val)
                            : (_) {},
                        Icons.chat_bubble_outline_rounded,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      _buildPermissionPicker(
                        'Who can add members',
                        _whoCanAddMembers,
                        _isAdmin
                            ? (val) => setState(() => _whoCanAddMembers = val)
                            : (_) {},
                        Icons.person_add_alt_1_rounded,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),
                _buildSectionTitle('Admin Powers'),
                const SizedBox(height: 12),
                _buildCard(
                  child: Column(
                    children: [
                      _buildPermissionPicker(
                        'Who can edit group info',
                        _whoCanEditInfo,
                        _isAdmin
                            ? (val) => setState(() => _whoCanEditInfo = val)
                            : (_) {},
                        Icons.edit_note_rounded,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      _buildPermissionPicker(
                        'Who can pin messages',
                        _whoCanPin,
                        _isAdmin
                            ? (val) => setState(() => _whoCanPin = val)
                            : (_) {},
                        Icons.push_pin_outlined,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),
                _buildSectionTitle('Advanced Features'),
                const SizedBox(height: 12),
                _buildCard(
                  child: Column(
                    children: [
                      _buildSwitchTile(
                        title: 'Allow reactions',
                        subtitle: 'Members can use emoji reactions',
                        value: _allowReactions,
                        onChanged: _isAdmin
                            ? (val) => setState(() => _allowReactions = val)
                            : null,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      _buildSwitchTile(
                        title: 'Allow replies',
                        subtitle: 'Members can reply to messages',
                        value: _allowReplies,
                        onChanged: _isAdmin
                            ? (val) => setState(() => _allowReplies = val)
                            : null,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      _buildSwitchTile(
                        title: 'Allow forwarding',
                        subtitle: 'Members can forward to other chats',
                        value: _allowForwarding,
                        onChanged: _isAdmin
                            ? (val) => setState(() => _allowForwarding = val)
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 40),
              ],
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
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: child,
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return SwitchListTile(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      value: value,
      onChanged: onChanged,
      activeTrackColor: Theme.of(context).colorScheme.primary,
    );
  }

  Widget _buildPermissionPicker(
    String title,
    String value,
    Function(String) onChanged,
    IconData icon,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: _permissionOptions.map((option) {
                final isSelected = value == option['value'];
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(option['label']!),
                    selected: isSelected,
                    onSelected: _isAdmin
                        ? (selected) {
                            if (selected) {
                              HapticFeedback.lightImpact();
                              onChanged(option['value']!);
                            }
                          }
                        : null,
                    selectedColor: Theme.of(
                      context,
                    ).colorScheme.primaryContainer,
                    checkmarkColor: Theme.of(
                      context,
                    ).colorScheme.onPrimaryContainer,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : Theme.of(context).colorScheme.onSurface,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _savePermissions() async {
    if (!_isAdmin) return;
    HapticFeedback.heavyImpact();

    if (widget.groupId == null) {
      Navigator.pop(
        context,
        GroupPermissionsResult(
          whoCanSend: _whoCanSend,
          whoCanAddMembers: _whoCanAddMembers,
          whoCanEditInfo: _whoCanEditInfo,
          whoCanPin: _whoCanPin,
          allowReactions: _allowReactions,
          allowReplies: _allowReplies,
          allowForwarding: _allowForwarding,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final repo = context.read<ChatRepository>();
      final updatedMetadata = Map<String, dynamic>.from(_group?.metadata ?? {});
      updatedMetadata['who_can_edit_info'] = _whoCanEditInfo;
      updatedMetadata['who_can_pin'] = _whoCanPin;
      updatedMetadata['allow_reactions'] = _allowReactions;
      updatedMetadata['allow_replies'] = _allowReplies;
      updatedMetadata['allow_forwarding'] = _allowForwarding;
      updatedMetadata['members_can_invite'] = _whoCanAddMembers == 'all';

      await repo.updateChatPermissions(
        chatId: widget.groupId!,
        whoCanSend: _whoCanSend,
        whoCanAddMembers: _whoCanAddMembers,
        metadata: updatedMetadata,
      );

      if (mounted) {
        AppSnackbar.success('Group permissions updated');
        Navigator.pop(context);
      }
    } catch (e, st) {
      logE(
        'GroupPermissionsScreen.savePermissions error',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        AppSnackbar.error('Failed to update permissions');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}
