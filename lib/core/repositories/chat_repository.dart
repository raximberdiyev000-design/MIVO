import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_summary.dart';
import '../services/supabase_providers.dart';

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(
    ref.watch(supabaseClientProvider),
    () => ref.read(currentUserIdProvider),
  ),
);

class ChatRepository {
  ChatRepository(this._client, this._uid);
  final SupabaseClient _client;
  final String? Function() _uid;

  Future<List<ChatSummary>> fetchChats({String? conversationId}) async {
    final rows = await _client.rpc(
      'get_chat_list',
      params: conversationId == null ? {} : {'p_conversation': conversationId},
    );
    return (rows as List)
        .map((r) => ChatSummary.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  Future<String> getOrCreatePrivateChat(String otherUserId) async {
    final id = await _client
        .rpc('get_or_create_private_chat', params: {'other': otherUserId});
    return id as String;
  }

  Future<void> _setFlag(String cid, String column, bool value) async {
    await _client
        .from('conversation_members')
        .update({column: value})
        .eq('conversation_id', cid)
        .eq('user_id', _uid()!);
  }

  Future<void> setPinned(String cid, bool v) => _setFlag(cid, 'is_pinned', v);
  Future<void> setArchived(String cid, bool v) =>
      _setFlag(cid, 'is_archived', v);
  Future<void> setMuted(String cid, bool v) => _setFlag(cid, 'is_muted', v);

  /// Marks incoming messages across all chats as delivered to this device.
  Future<void> markAllDelivered() => _client.rpc('mark_all_delivered');
}
