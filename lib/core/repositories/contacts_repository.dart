import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/extras.dart';
import '../models/profile.dart';
import '../services/supabase_providers.dart';

final contactsRepositoryProvider = Provider<ContactsRepository>(
  (ref) => ContactsRepository(
    ref.watch(supabaseClientProvider),
    () => ref.read(currentUserIdProvider),
  ),
);

/// My contacts, alphabetically.
final contactsProvider =
    FutureProvider.autoDispose<List<ContactEntry>>((ref) {
  ref.watch(currentUserIdProvider);
  return ref.read(contactsRepositoryProvider).fetchContacts();
});

/// People I have blocked.
final blockedUsersProvider =
    FutureProvider.autoDispose<List<Profile>>((ref) {
  ref.watch(currentUserIdProvider);
  return ref.read(contactsRepositoryProvider).fetchBlocked();
});

class ContactsRepository {
  ContactsRepository(this._client, this._uid);
  final SupabaseClient _client;
  final String? Function() _uid;

  String get _me {
    final id = _uid();
    if (id == null) throw StateError('Not signed in');
    return id;
  }

  Future<List<ContactEntry>> fetchContacts() async {
    final rows = await _client
        .from('contacts')
        .select(
            'nickname, profile:profiles!contacts_contact_id_fkey(${Profile.columns})')
        .eq('owner_id', _me);
    final list = (rows as List)
        .where((r) => r['profile'] != null)
        .map((r) => ContactEntry(
              profile: Profile.fromMap(r['profile'] as Map<String, dynamic>),
              nickname: r['nickname'] as String?,
            ))
        .toList()
      ..sort((a, b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
    return list;
  }

  Future<bool> isContact(String userId) async {
    final row = await _client
        .from('contacts')
        .select('contact_id')
        .eq('owner_id', _me)
        .eq('contact_id', userId)
        .maybeSingle();
    return row != null;
  }

  Future<void> addContact(String userId) async {
    if (userId == _me) throw ArgumentError('You cannot add yourself.');
    await _client
        .from('contacts')
        .upsert({'owner_id': _me, 'contact_id': userId});
  }

  Future<void> removeContact(String userId) async {
    await _client
        .from('contacts')
        .delete()
        .eq('owner_id', _me)
        .eq('contact_id', userId);
  }

  // ---------- blocking ----------

  Future<List<Profile>> fetchBlocked() async {
    final rows = await _client
        .from('blocked_users')
        .select(
            'profile:profiles!blocked_users_blocked_id_fkey(${Profile.columns})')
        .eq('blocker_id', _me);
    return (rows as List)
        .where((r) => r['profile'] != null)
        .map((r) => Profile.fromMap(r['profile'] as Map<String, dynamic>))
        .toList();
  }

  Future<bool> isBlocked(String userId) async {
    final row = await _client
        .from('blocked_users')
        .select('blocked_id')
        .eq('blocker_id', _me)
        .eq('blocked_id', userId)
        .maybeSingle();
    return row != null;
  }

  Future<void> block(String userId) async {
    if (userId == _me) throw ArgumentError('You cannot block yourself.');
    await _client
        .from('blocked_users')
        .upsert({'blocker_id': _me, 'blocked_id': userId});
  }

  Future<void> unblock(String userId) async {
    await _client
        .from('blocked_users')
        .delete()
        .eq('blocker_id', _me)
        .eq('blocked_id', userId);
  }

  // ---------- reporting ----------

  Future<void> reportUser(String userId, String reason) =>
      _report(reason, userId: userId);

  Future<void> reportMessage(String messageId, String senderId, String reason) =>
      _report(reason, userId: senderId, messageId: messageId);

  Future<void> _report(String reason, {String? userId, String? messageId}) async {
    final r = reason.trim();
    if (r.length < 3) throw ArgumentError('Please describe the problem.');
    if (r.length > 500) throw ArgumentError('Reason is too long.');
    await _client.from('reports').insert({
      'reporter_id': _me,
      if (userId != null) 'reported_user_id': userId,
      if (messageId != null) 'message_id': messageId,
      'reason': r,
    });
  }
}
