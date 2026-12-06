import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/message.dart';
import '../services/supabase_providers.dart';

final messageRepositoryProvider = Provider<MessageRepository>(
  (ref) => MessageRepository(
    ref.watch(supabaseClientProvider),
    () => ref.read(currentUserIdProvider),
  ),
);

class MessageRepository {
  MessageRepository(this._client, this._uid);
  final SupabaseClient _client;
  final String? Function() _uid;

  static const pageSize = 30;
  static const maxLength = 4000;

  String get _me {
    final id = _uid();
    if (id == null) throw StateError('Not signed in');
    return id;
  }

  /// Newest-first page. Pass the oldest loaded message as [before] to get
  /// the next (older) page using keyset pagination on (created_at, id).
  Future<List<Message>> fetchPage(String cid, {Message? before}) async {
    var q = _client.from('messages').select().eq('conversation_id', cid);
    if (before != null) {
      final t = before.createdAt.toUtc().toIso8601String();
      q = q.or('created_at.lt.$t,and(created_at.eq.$t,id.lt.${before.id})');
    }
    final rows = await q
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(pageSize);
    return (rows as List)
        .map((r) => Message.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  Future<Message> sendText(String cid, String body, {String? replyToId}) async {
    final text = body.trim();
    if (text.isEmpty) throw ArgumentError('Message is empty.');
    if (text.length > maxLength) {
      throw ArgumentError('Message is too long (max $maxLength characters).');
    }
    final row = await _client
        .from('messages')
        .insert({
          'conversation_id': cid,
          'sender_id': _me,
          'kind': 'text',
          'body': text,
          if (replyToId != null) 'reply_to_id': replyToId,
        })
        .select()
        .single();
    return Message.fromMap(row);
  }

  Future<Message> edit(String id, String body) async {
    final text = body.trim();
    if (text.isEmpty) throw ArgumentError('Message is empty.');
    if (text.length > maxLength) {
      throw ArgumentError('Message is too long (max $maxLength characters).');
    }
    final row = await _client
        .from('messages')
        .update({'body': text})
        .eq('id', id)
        .select()
        .single();
    return Message.fromMap(row);
  }

  /// "Delete for everyone": the body is blanked so content is gone server-side.
  Future<Message> softDelete(String id) async {
    final row = await _client
        .from('messages')
        .update({
          'body': '',
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .select()
        .single();
    return Message.fromMap(row);
  }

  /// Server-side `mark_read`: sets last_read_at = now() and delivered_at.
  Future<void> markRead(String cid) =>
      _client.rpc('mark_read', params: {'cid': cid});

  /// When the other participant last read this (private) conversation.
  Future<DateTime?> fetchOtherReadAt(String cid) async {
    final rows = await _client
        .from('conversation_members')
        .select('last_read_at')
        .eq('conversation_id', cid)
        .neq('user_id', _me)
        .limit(1);
    final list = rows as List;
    if (list.isEmpty) return null;
    return DateTime.parse(list.first['last_read_at'] as String).toLocal();
  }
}
