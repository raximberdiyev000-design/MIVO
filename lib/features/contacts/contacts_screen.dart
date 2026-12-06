import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/navigation/app_router.dart';
import '../../core/repositories/contacts_repository.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/user_avatar.dart';

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contacts = ref.watch(contactsProvider);
    final q = _search.text.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          IconButton(
            tooltip: 'Find people',
            icon: const Icon(Icons.person_add_alt_1_rounded),
            onPressed: () => context.push(Routes.newChat),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search contacts',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          Expanded(
            child: contacts.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load contacts',
                message: describeError(e),
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(contactsProvider),
              ),
              data: (all) {
                final list = all
                    .where((c) =>
                        q.isEmpty ||
                        c.displayName.toLowerCase().contains(q) ||
                        (c.profile.username ?? '').contains(q))
                    .toList();
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(contactsProvider);
                    await ref.read(contactsProvider.future);
                  },
                  child: list.isEmpty
                      ? ListView(children: [
                          SizedBox(
                            height: 420,
                            child: EmptyState(
                              icon: Icons.people_outline_rounded,
                              title: q.isEmpty ? 'No contacts yet' : 'No results',
                              message: q.isEmpty
                                  ? 'Tap the + button to find people by username.'
                                  : null,
                              actionLabel: q.isEmpty ? 'Find people' : null,
                              onAction: q.isEmpty
                                  ? () => context.push(Routes.newChat)
                                  : null,
                            ),
                          ),
                        ])
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final c = list[i];
                            return ListTile(
                              leading: UserAvatar(
                                name: c.displayName,
                                avatarPath: c.profile.avatarPath,
                                onlineUserId: c.profile.id,
                              ),
                              title: Text(c.displayName,
                                  style: theme.textTheme.titleMedium),
                              subtitle: Text('@${c.profile.username ?? ''}'),
                              onTap: () =>
                                  context.push(Routes.user(c.profile.id)),
                            );
                          },
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
