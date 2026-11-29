import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/logger.dart';
import '../../../providers/chat_provider.dart';
import '../../../model/chat_model.dart';
import 'package:time_chart/widgets/custom_text_field.dart';

/// Used to return values when modifying permissions before creating a community
class CommunityPermissionsResult {
  final bool requireApproval;
  final bool membersCanInvite;
  final bool adminsOnlyPost;
  final List<String> rules;

  CommunityPermissionsResult({
    required this.requireApproval,
    required this.membersCanInvite,
    required this.adminsOnlyPost,
    required this.rules,
  });
}

class CommunityPermissionsScreen extends StatefulWidget {
  final String? communityId;
  final bool initialRequireApproval;
  final bool initialMembersCanInvite;
  final bool initialAdminsOnlyPost;
  final List<String>? initialRules;

  const CommunityPermissionsScreen({
    super.key,
    this.communityId,
    this.initialRequireApproval = false,
    this.initialMembersCanInvite = true,
    this.initialAdminsOnlyPost = false,
    this.initialRules,
  });

  @override
  State<CommunityPermissionsScreen> createState() =>
      _CommunityPermissionsScreenState();
}

class _CommunityPermissionsScreenState
    extends State<CommunityPermissionsScreen> {
  bool _isLoading = false;
  bool _isSaving = false;
  bool _isAdmin = true;
  ChatModel? _community;

  late bool _requireApproval;
  late bool _membersCanInvite;
  late bool _adminsOnlyPost;
  late List<String> _rules;

  final TextEditingController _ruleController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _requireApproval = widget.initialRequireApproval;
    _membersCanInvite = widget.initialMembersCanInvite;
    _adminsOnlyPost = widget.initialAdminsOnlyPost;
    _rules = List<String>.from(widget.initialRules ?? []);

    if (widget.communityId != null) {
      _loadData();
    }
  }

  @override
  void dispose() {
    _ruleController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final chatProvider = context.read<ChatProvider>();
      final chatRepo = context.read<ChatRepository>();
      final community = await chatProvider.getChatById(widget.communityId!);
      final isAdmin = await chatRepo.isCurrentUserAdmin(widget.communityId!);

      if (mounted && community != null) {
        setState(() {
          _community = community;
          _isAdmin = isAdmin;
          _requireApproval = community.metadata['require_approval'] ?? false;
          _membersCanInvite = community.metadata['members_can_invite'] ?? true;
          _adminsOnlyPost = community.metadata['admins_only_post'] ?? false;
          _rules = List<String>.from(community.metadata['rules'] ?? []);
        });
      }
    } catch (e, st) {
      logE(
        'CommunityPermissionsScreen.loadData error',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        AppSnackbar.error('Could not load community permissions.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _savePermissions() async {
    if (!_isAdmin) return;
    HapticFeedback.lightImpact();

    if (widget.communityId == null) {
      // Return state to parent if we are in creation mode
      Navigator.pop(
        context,
        CommunityPermissionsResult(
          requireApproval: _requireApproval,
          membersCanInvite: _membersCanInvite,
          adminsOnlyPost: _adminsOnlyPost,
          rules: _rules,
        ),
      );
      return;
    }

    // Save directly if modifying an existing community
    if (_community == null) return;
    setState(() => _isSaving = true);

    try {
      final repo = context.read<ChatRepository>();

      final updatedMetadata = Map<String, dynamic>.from(_community!.metadata);
      updatedMetadata['require_approval'] = _requireApproval;
      updatedMetadata['members_can_invite'] = _membersCanInvite;
      updatedMetadata['admins_only_post'] = _adminsOnlyPost;
      updatedMetadata['rules'] = _rules;

      await repo.updateChatPermissions(
        chatId: widget.communityId!,
        whoCanSend: _adminsOnlyPost ? 'admins' : 'all',
        whoCanAddMembers: _membersCanInvite ? 'all' : 'admins',
        metadata: updatedMetadata,
      );

      if (mounted) {
        AppSnackbar.success('Permissions & rules updated');
        Navigator.pop(context);
      }
    } catch (e, st) {
      logE(
        'CommunityPermissionsScreen.savePermissions error',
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

  void _addRule() {
    if (!_isAdmin) return;
    final text = _ruleController.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _rules.add(text);
      _ruleController.clear();
    });
  }

  void _removeRule(int index) {
    if (!_isAdmin) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _rules.removeAt(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Guidelines & Security',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        centerTitle: true,
        backgroundColor: colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 1,
        actions: [
          if (_isAdmin && !_isLoading)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: _isSaving ? null : _savePermissions,
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: FuturisticLoadingIndicator(
                          radius: 9,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        widget.communityId == null ? 'Apply' : 'Save',
                        style: const TextStyle(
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
                            'Read-Only View: Only Community Admins can modify rules and permissions.',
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

                _buildSectionTitle('Privacy & Access'),
                const SizedBox(height: 12),
                _buildCard(
                  child: Column(
                    children: [
                      _buildSwitchTile(
                        title: 'Require Admin Approval',
                        subtitle:
                            'New members must be approved by an admin before they can join.',
                        value: _requireApproval,
                        onChanged: _isAdmin
                            ? (val) => setState(() => _requireApproval = val)
                            : null,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      _buildSwitchTile(
                        title: 'Members Can Invite',
                        subtitle:
                            'Allow regular members to invite others to the community.',
                        value: _membersCanInvite,
                        onChanged: _isAdmin
                            ? (val) => setState(() => _membersCanInvite = val)
                            : null,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                _buildSectionTitle('Engagement Controls'),
                const SizedBox(height: 12),
                _buildCard(
                  child: _buildSwitchTile(
                    title: 'Admins Only Posting',
                    subtitle:
                        'Restrict posting to only admins and moderators. Regular members can only read.',
                    value: _adminsOnlyPost,
                    onChanged: _isAdmin
                        ? (val) => setState(() => _adminsOnlyPost = val)
                        : null,
                  ),
                ),

                const SizedBox(height: 24),

                _buildSectionTitle('Community Rules'),
                const SizedBox(height: 8),
                Text(
                  'Define the standards for your community. Members must agree to these rules before joining.',
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 16),

                // Rules List
                if (_rules.isNotEmpty)
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _rules.length,
                    itemBuilder: (context, index) {
                      return _buildRuleTile(index, _rules[index]);
                    },
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        'No rules defined yet.',
                        style: TextStyle(
                          color: colorScheme.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  ),

                if (_isAdmin) ...[
                  const SizedBox(height: 16),
                  // Add Rule Input
                  Row(
                    children: [
                      Expanded(
                        child: CustomTextField(
                          controller: _ruleController,
                          hint: 'Add a new rule...',
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _addRule(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: _ruleController.text.trim().isEmpty
                            ? null
                            : _addRule,
                        icon: const Icon(Icons.add_circle_rounded),
                        color: colorScheme.primary,
                        iconSize: 40,
                      ),
                    ],
                  ),
                ],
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

  Widget _buildRuleTile(int index, String rule) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            child: Text(
              '${index + 1}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          title: Text(
            rule,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
          trailing: _isAdmin
              ? IconButton(
                  icon: Icon(
                    Icons.remove_circle_outline_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: () => _removeRule(index),
                )
              : null,
        ),
      ),
    );
  }
}
