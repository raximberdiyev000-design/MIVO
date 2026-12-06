import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/chat_summary.dart';
import '../../core/navigation/app_router.dart';
import '../../core/services/supabase_providers.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/user_avatar.dart';
import 'chat_list_provider.dart';

class ChatsScreen extends ConsumerStatefulWidget {
  const ChatsScreen({super.key});

  @override
  ConsumerState<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends ConsumerState<ChatsScreen> {
  final _search = TextEditingController();
  bool _archived = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _actions(ChatSummary chat) async {
    final notifier = ref.read(chatListProvider.notifier);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(chat.isPinned
                  ? Icons.push_pin_outlined
                  : Icons.push_pin_rounded),
              title: Text(chat.isPinned ? 'Unpin' : 'Pin to top'),
              onTap: () => Navigator.pop(c, 'pin'),
            ),
            ListTile(
              leading: Icon(chat.isArchived
                  ? Icons.unarchive_rounded
                  : Icons.archive_rounded),
              title: Text(chat.isArchived ? 'Unarchive' : 'Archive'),
              onTap: () => Navigator.pop(c, 'archive'),
            ),
            ListTile(
              leading: Icon(chat.isMuted
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_off_rounded),
              title: Text(chat.isMuted ? 'Unmute' : 'Mute notifications'),
              onTap: () => Navigator.pop(c, 'mute'),
            ),
          ],
        ),
      ),
    );
    try {
      if (action == 'mute') await notifier.setMuted(chat.conversationId, !chat.isMuted);
      if (action == 'pin') await notifier.setPinned(chat.conversationId, !chat.isPinned);
      if (action == 'archive') {
        await notifier.setArchived(chat.conversationId, !chat.isArchived);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chats = ref.watch(chatListProvider);
    final myId = ref.watch(currentUserIdProvider);
    final query = _search.text.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(title: const Text('Chats')),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final choice = await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            builder: (c) => SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                  leading: const Icon(Icons.person_rounded),
                  title: const Text('New chat'),
                  onTap: () => Navigator.pop(c, 'chat'),
                ),
                ListTile(
                  leading: const Icon(Icons.group_rounded),
                  title: const Text('New group'),
                  onTap: () => Navigator.pop(c, 'group'),
                ),
              ]),
            ),
          );
          if (!context.mounted || choice == null) return;
          context.push(choice == 'group' ? Routes.newGroup : Routes.newChat);
        },
        child: const Icon(Icons.edit_rounded),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search chats',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: !_archived,
                  onSelected: (_) => setState(() => _archived = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Archived'),
                  selected: _archived,
                  onSelected: (_) => setState(() => _archived = true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: chats.when(
              loading: () => const _SkeletonList(),
              error: (e, _) => EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load chats',
                message: describeError(e),
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(chatListProvider),
              ),
              data: (all) {
                final list = all.where((c) {
                  if (c.isArchived != _archived) return false;
                  if (query.isEmpty) return true;
                  return c.title.toLowerCase().contains(query) ||
                      (c.otherUsername ?? '').toLowerCase().contains(query);
                }).toList();

                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(chatListProvider.notifier).refresh(),
                  child: list.isEmpty
                      ? ListView(children: [
                          SizedBox(
                            height: 420,
                            child: EmptyState(
                              icon: _archived
                                  ? Icons.archive_outlined
                                  : Icons.forum_outlined,
                              title: query.isNotEmpty
                                  ? 'No results'
                                  : (_archived
                                      ? 'No archived chats'
                                      : 'No conversations yet'),
                              message: query.isNotEmpty || _archived
                                  ? null
                                  : 'Tap the pencil button to start a chat.',
                            ),
                          ),
                        ])
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final chat = list[i];
                            // Telegram'dagi kabi surib amal bajarish:
                            // o'ngga — qadash, chapga — arxivlash.
                            return Dismissible(
                              key: ValueKey('chat_${chat.conversationId}'),
                              background: _SwipeBackground(
                                color: theme.colorScheme.primary,
                                icon: chat.isPinned
                                    ? Icons.push_pin_outlined
                                    : Icons.push_pin_rounded,
                                label: chat.isPinned ? 'Unpin' : 'Pin',
                                alignment: Alignment.centerLeft,
                              ),
                              secondaryBackground: _SwipeBackground(
                                color: Colors.blueGrey,
                                icon: chat.isArchived
                                    ? Icons.unarchive_rounded
                                    : Icons.archive_rounded,
                                label: chat.isArchived ? 'Unarchive' : 'Archive',
                                alignment: Alignment.centerRight,
                              ),
                              confirmDismiss: (dir) async {
                                final notifier =
                                    ref.read(chatListProvider.notifier);
                                try {
                                  if (dir == DismissDirection.startToEnd) {
                                    await notifier.setPinned(
                                        chat.conversationId, !chat.isPinned);
                                  } else {
                                    await notifier.setArchived(
                                        chat.conversationId, !chat.isArchived);
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                            content: Text(describeError(e))));
                                  }
                                }
                                return false; // ro'yxat o'zi yangilanadi
                              },
                              child: _ChatTile(
                                chat: chat,
                                myId: myId,
                                onTap: () =>
                                    context.push(Routes.chat(chat.conversationId)),
                                onLongPress: () => _actions(chat),
                                theme: theme,
                              ),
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

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.color,
    required this.icon,
    required this.label,
    required this.alignment,
  });

  final Color color;
  final IconData icon;
  final String label;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: color,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(
                  color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.chat,
    required this.myId,
    required this.onTap,
    required this.onLongPress,
    required this.theme,
  });

  final ChatSummary chat;
  final String? myId;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final hasUnread = chat.unread > 0;
    return ListTile(
      onTap: onTap,
      onLongPress: onLongPress,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: UserAvatar(
        name: chat.title,
        avatarPath: chat.avatarPath,
        bucket: chat.avatarBucket,
        onlineUserId: chat.isPrivate ? chat.otherUserId : null,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(chat.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium),
          ),
          if (chat.lastMessageAt != null)
            Text(
              formatChatTime(chat.lastMessageAt!),
              style: theme.textTheme.bodySmall?.copyWith(
                color: hasUnread
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      subtitle: Row(
        children: [
          Expanded(
            child: Text(
              chat.preview(myId),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: hasUnread
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: hasUnread ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          if (chat.isMuted)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(Icons.volume_off_rounded,
                  size: 16, color: theme.colorScheme.onSurfaceVariant),
            ),
          if (chat.isPinned)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(Icons.push_pin_rounded,
                  size: 16, color: theme.colorScheme.onSurfaceVariant),
            ),
          if (hasUnread)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              constraints: const BoxConstraints(minWidth: 22),
              decoration: BoxDecoration(
                color: chat.isMuted
                    ? theme.colorScheme.outline
                    : theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                chat.unread > 99 ? '99+' : '${chat.unread}',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: theme.colorScheme.onPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

class _SkeletonList extends StatefulWidget {
  const _SkeletonList();

  @override
  State<_SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<_SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHighest;
    return FadeTransition(
      opacity: Tween<double>(begin: 0.4, end: 1).animate(_c),
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 8,
        itemBuilder: (_, __) => ListTile(
          leading: CircleAvatar(radius: 26, backgroundColor: base),
          title: Container(
              height: 14,
              margin: const EdgeInsets.only(right: 120),
              decoration: BoxDecoration(
                  color: base, borderRadius: BorderRadius.circular(7))),
          subtitle: Container(
              height: 12,
              margin: const EdgeInsets.only(top: 6, right: 40),
              decoration: BoxDecoration(
                  color: base, borderRadius: BorderRadius.circular(6))),
        ),
      ),
    );
  }
}
