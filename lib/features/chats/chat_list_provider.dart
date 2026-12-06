import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/chat_summary.dart';
import '../../core/repositories/chat_repository.dart';
import '../../core/services/supabase_providers.dart';

/// Chat list, kept fresh by Supabase Realtime. Any change to messages or
/// memberships visible to me triggers a debounced refetch (one cheap RPC),
/// and a reconnect also triggers a refetch so nothing is missed offline.
class ChatListNotifier extends AsyncNotifier<List<ChatSummary>> {
  Timer? _debounce;
  bool _disposed = false;

  @override
  Future<List<ChatSummary>> build() async {
    final uid = ref.watch(currentUserIdProvider);
    if (uid == null) return [];

    final client = ref.read(supabaseClientProvider);
    var wasSubscribed = false;
    final channel = client
        .channel('chatlist:$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (_) => _scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversation_members',
          callback: (_) => _scheduleRefresh(),
        )
        .subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        if (wasSubscribed) _scheduleRefresh();
        wasSubscribed = true;
      }
    });

    ref.onDispose(() {
      _disposed = true;
      _debounce?.cancel();
      client.removeChannel(channel);
    });

    final repo = ref.read(chatRepositoryProvider);
    unawaited(repo.markAllDelivered().catchError((_) {}));
    return repo.fetchChats();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), refresh);
  }

  /// Refetches without flashing a loading state; keeps old data on failure.
  Future<void> refresh() async {
    if (_disposed) return;
    final repo = ref.read(chatRepositoryProvider);
    try {
      unawaited(repo.markAllDelivered().catchError((_) {}));
      final list = await repo.fetchChats();
      if (!_disposed) state = AsyncData(list);
    } catch (e, st) {
      if (!_disposed && !state.hasValue) state = AsyncError(e, st);
    }
  }

  Future<void> setPinned(String cid, bool v) async {
    await ref.read(chatRepositoryProvider).setPinned(cid, v);
    await refresh();
  }

  Future<void> setMuted(String cid, bool v) async {
    await ref.read(chatRepositoryProvider).setMuted(cid, v);
    await refresh();
  }

  Future<void> setArchived(String cid, bool v) async {
    await ref.read(chatRepositoryProvider).setArchived(cid, v);
    await refresh();
  }
}

final chatListProvider =
    AsyncNotifierProvider<ChatListNotifier, List<ChatSummary>>(
        ChatListNotifier.new);

/// Single chat header info (title, avatar, other user).
final chatInfoProvider =
    FutureProvider.autoDispose.family<ChatSummary?, String>((ref, cid) async {
  final list =
      await ref.read(chatRepositoryProvider).fetchChats(conversationId: cid);
  return list.isEmpty ? null : list.first;
});
