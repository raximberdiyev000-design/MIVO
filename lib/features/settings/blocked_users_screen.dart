import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/repositories/contacts_repository.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/user_avatar.dart';

class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(blockedUsersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked users')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load blocked users',
          message: describeError(e),
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(blockedUsersProvider),
        ),
        data: (list) => list.isEmpty
            ? const EmptyState(
                icon: Icons.block_rounded,
                title: 'No blocked users',
                message: 'People you block will appear here.',
              )
            : ListView.builder(
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final p = list[i];
                  return ListTile(
                    leading:
                        UserAvatar(name: p.title, avatarPath: p.avatarPath),
                    title: Text(p.title),
                    subtitle: Text('@${p.username ?? ''}'),
                    trailing: TextButton(
                      onPressed: () async {
                        try {
                          await ref
                              .read(contactsRepositoryProvider)
                              .unblock(p.id);
                          ref.invalidate(blockedUsersProvider);
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(describeError(e))));
                          }
                        }
                      },
                      child: const Text('Unblock'),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
