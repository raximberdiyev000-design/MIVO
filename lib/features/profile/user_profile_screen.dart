import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/profile.dart';
import '../../core/navigation/app_router.dart';
import '../../core/repositories/chat_repository.dart';
import '../../core/repositories/contacts_repository.dart';
import '../../core/repositories/profile_repository.dart';
import '../../core/services/supabase_providers.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/user_avatar.dart';
import 'report_dialog.dart';

/// Profile preview of another user: message, add/remove contact, block, report.
class UserProfileScreen extends ConsumerStatefulWidget {
  const UserProfileScreen({super.key, required this.userId});
  final String userId;

  @override
  ConsumerState<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends ConsumerState<UserProfileScreen> {
  bool? _isContact;
  bool? _isBlocked;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadRelations();
  }

  Future<void> _loadRelations() async {
    try {
      final repo = ref.read(contactsRepositoryProvider);
      final c = await repo.isContact(widget.userId);
      final b = await repo.isBlocked(widget.userId);
      if (mounted) {
        setState(() {
          _isContact = c;
          _isBlocked = b;
        });
      }
    } catch (_) {/* buttons stay disabled until loaded */}
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _snack(describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _message() => _run(() async {
        final id = await ref
            .read(chatRepositoryProvider)
            .getOrCreatePrivateChat(widget.userId);
        if (mounted) context.push(Routes.chat(id));
      });

  Future<void> _toggleContact() => _run(() async {
        final repo = ref.read(contactsRepositoryProvider);
        if (_isContact == true) {
          await repo.removeContact(widget.userId);
        } else {
          await repo.addContact(widget.userId);
        }
        ref.invalidate(contactsProvider);
        if (mounted) setState(() => _isContact = !(_isContact ?? false));
      });

  Future<void> _toggleBlock(Profile p) async {
    final blocking = _isBlocked != true;
    if (blocking) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Block ${p.title}?'),
          content: const Text(
              'They will not be able to message you, and you will not be able to message them.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Block')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _run(() async {
      final repo = ref.read(contactsRepositoryProvider);
      blocking
          ? await repo.block(widget.userId)
          : await repo.unblock(widget.userId);
      ref.invalidate(blockedUsersProvider);
      if (mounted) setState(() => _isBlocked = blocking);
    });
  }

  Future<void> _report(Profile p) async {
    final reason = await askReportReason(context, title: 'Report ${p.title}');
    if (reason == null) return;
    await _run(() async {
      await ref.read(contactsRepositoryProvider).reportUser(p.id, reason);
      _snack('Report sent. Thank you.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final async = ref.watch(profileByIdProvider(widget.userId));
    final me = ref.watch(currentUserIdProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load profile',
          message: describeError(e),
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(profileByIdProvider(widget.userId)),
        ),
        data: (p) {
          if (p == null) {
            return const EmptyState(
                icon: Icons.person_off_rounded, title: 'User not found');
          }
          final isMe = p.id == me;
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: UserAvatar(
                    name: p.title,
                    avatarPath: p.avatarPath,
                    radius: 56,
                    onlineUserId: isMe ? null : p.id),
              ),
              const SizedBox(height: 16),
              Center(child: Text(p.title, style: theme.textTheme.headlineMedium)),
              if (p.username != null)
                Center(
                  child: Text('@${p.username}',
                      style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                ),
              if (p.bio.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(p.bio,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge),
              ],
              const SizedBox(height: 28),
              if (isMe)
                FilledButton(
                  onPressed: () => context.push(Routes.editProfile),
                  child: const Text('Edit profile'),
                )
              else ...[
                FilledButton.icon(
                  onPressed:
                      (_busy || _isBlocked == true) ? null : _message,
                  icon: const Icon(Icons.chat_bubble_rounded),
                  label: Text(_isBlocked == true ? 'Blocked' : 'Message'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: (_busy || _isContact == null) ? null : _toggleContact,
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54)),
                  icon: Icon(_isContact == true
                      ? Icons.person_remove_rounded
                      : Icons.person_add_rounded),
                  label: Text(_isContact == true
                      ? 'Remove from contacts'
                      : 'Add to contacts'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed:
                      (_busy || _isBlocked == null) ? null : () => _toggleBlock(p),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54)),
                  icon: Icon(_isBlocked == true
                      ? Icons.lock_open_rounded
                      : Icons.block_rounded),
                  label: Text(_isBlocked == true ? 'Unblock' : 'Block'),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: _busy ? null : () => _report(p),
                  icon: Icon(Icons.flag_rounded, color: theme.colorScheme.error),
                  label: Text('Report',
                      style: TextStyle(color: theme.colorScheme.error)),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
