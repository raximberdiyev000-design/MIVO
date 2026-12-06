import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/models/extras.dart';
import '../../core/models/profile.dart';
import '../../core/navigation/app_router.dart';
import '../../core/repositories/group_repository.dart';
import '../../core/services/supabase_providers.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/user_avatar.dart';
import '../chats/chat_list_provider.dart';

class GroupInfoScreen extends ConsumerStatefulWidget {
  const GroupInfoScreen({super.key, required this.chatId});
  final String chatId;

  @override
  ConsumerState<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends ConsumerState<GroupInfoScreen> {
  bool _busy = false;

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  void _refresh() {
    ref.invalidate(groupProvider(widget.chatId));
    ref.invalidate(chatInfoProvider(widget.chatId));
    ref.read(chatListProvider.notifier).refresh();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _refresh();
    } catch (e) {
      _snack(describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editText(GroupDetails g) async {
    final title = TextEditingController(text: g.title);
    final desc = TextEditingController(text: g.description);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Edit group'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: title,
                maxLength: 64,
                decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 8),
            TextField(
                controller: desc,
                maxLength: 300,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => ref.read(groupRepositoryProvider).updateInfo(g.id,
        title: title.text, description: desc.text));
  }

  Future<void> _changeAvatar(GroupDetails g) async {
    final f = await ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
    if (f == null) return;
    await _run(() async {
      final repo = ref.read(groupRepositoryProvider);
      final path = await repo.uploadAvatar(g.id, await f.readAsBytes(), f.name);
      await repo.updateInfo(g.id, avatarPath: path);
    });
  }

  Future<void> _addMembers(GroupDetails g) async {
    final picked = await context.push<List<Profile>>(
      Routes.pickUsers,
      extra: g.members.map((m) => m.profile.id).toSet(),
    );
    if (picked == null || picked.isEmpty) return;
    await _run(() => ref
        .read(groupRepositoryProvider)
        .addMembers(g.id, picked.map((p) => p.id).toList()));
  }

  Future<void> _memberActions(GroupDetails g, GroupMember m) async {
    final me = ref.read(currentUserIdProvider);
    if (m.profile.id == me) return;
    final canRemove = g.iAmAdmin && !m.isOwner;
    final canRole = g.iAmOwner && !m.isOwner;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.person_rounded),
            title: const Text('View profile'),
            onTap: () => Navigator.pop(c, 'view'),
          ),
          if (canRole)
            ListTile(
              leading: Icon(m.role == 'admin'
                  ? Icons.remove_moderator_rounded
                  : Icons.admin_panel_settings_rounded),
              title: Text(m.role == 'admin' ? 'Remove admin' : 'Make admin'),
              onTap: () => Navigator.pop(c, 'role'),
            ),
          if (canRemove)
            ListTile(
              leading: Icon(Icons.person_remove_rounded,
                  color: Theme.of(c).colorScheme.error),
              title: Text('Remove from group',
                  style: TextStyle(color: Theme.of(c).colorScheme.error)),
              onTap: () => Navigator.pop(c, 'remove'),
            ),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'view':
        context.push(Routes.user(m.profile.id));
      case 'role':
        await _run(() => ref.read(groupRepositoryProvider).setRole(
            g.id, m.profile.id, m.role == 'admin' ? 'member' : 'admin'));
      case 'remove':
        await _run(() =>
            ref.read(groupRepositoryProvider).removeMember(g.id, m.profile.id));
    }
  }

  Future<void> _leave(GroupDetails g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave group?'),
        content: Text(g.iAmOwner
            ? 'Ownership will be transferred to another member.'
            : 'You will stop receiving messages from this group.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Leave')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(groupRepositoryProvider).leave(g.id);
      await ref.read(chatListProvider.notifier).refresh();
      if (mounted) context.go(Routes.chats);
    } catch (e) {
      _snack(describeError(e));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final async = ref.watch(groupProvider(widget.chatId));
    final me = ref.watch(currentUserIdProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Group info')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load group',
          message: describeError(e),
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(groupProvider(widget.chatId)),
        ),
        data: (g) => ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 16),
            Center(
              child: GestureDetector(
                onTap: g.iAmAdmin && !_busy ? () => _changeAvatar(g) : null,
                child: UserAvatar(
                  name: g.title,
                  avatarPath: g.avatarPath,
                  bucket: 'chat-media',
                  radius: 52,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Center(child: Text(g.title, style: theme.textTheme.headlineMedium)),
            if (g.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
                child: Text(g.description,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant)),
              ),
            if (g.iAmAdmin) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: _busy ? null : () => _editText(g),
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: const Text('Edit name and description'),
                ),
              ),
              SwitchListTile(
                title: const Text('Only admins can post'),
                subtitle: const Text('Members can read but not send messages'),
                value: g.onlyAdminsPost,
                onChanged: _busy
                    ? null
                    : (v) => _run(() => ref
                        .read(groupRepositoryProvider)
                        .updateInfo(g.id, onlyAdminsPost: v)),
              ),
            ],
            const Divider(height: 32),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${g.members.length} members',
                        style: theme.textTheme.titleMedium),
                  ),
                  if (g.iAmAdmin)
                    TextButton.icon(
                      onPressed: _busy ? null : () => _addMembers(g),
                      icon: const Icon(Icons.person_add_rounded, size: 18),
                      label: const Text('Add'),
                    ),
                ],
              ),
            ),
            for (final m in g.members)
              ListTile(
                leading: UserAvatar(
                    name: m.profile.title,
                    avatarPath: m.profile.avatarPath,
                    radius: 22),
                title: Text(m.profile.id == me
                    ? '${m.profile.title} (you)'
                    : m.profile.title),
                subtitle: Text('@${m.profile.username ?? ''}'),
                trailing: m.isAdmin
                    ? Chip(
                        label: Text(m.isOwner ? 'Owner' : 'Admin'),
                        visualDensity: VisualDensity.compact)
                    : null,
                onTap: () => _memberActions(g, m),
              ),
            const Divider(height: 32),
            ListTile(
              leading: Icon(Icons.exit_to_app_rounded,
                  color: theme.colorScheme.error),
              title: Text('Leave group',
                  style: TextStyle(color: theme.colorScheme.error)),
              onTap: _busy ? null : () => _leave(g),
            ),
          ],
        ),
      ),
    );
  }
}
