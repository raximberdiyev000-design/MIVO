import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/extras.dart';
import '../models/profile.dart';
import '../services/supabase_providers.dart';

final groupRepositoryProvider = Provider<GroupRepository>(
  (ref) => GroupRepository(
    ref.watch(supabaseClientProvider),
    () => ref.read(currentUserIdProvider),
  ),
);

/// Group info + members + my role. Invalidate after any change.
final groupProvider =
    FutureProvider.autoDispose.family<GroupDetails, String>((ref, cid) {
  ref.watch(currentUserIdProvider);
  return ref.read(groupRepositoryProvider).fetch(cid);
});

class GroupRepository {
  GroupRepository(this._client, this._uid);
  final SupabaseClient _client;
  final String? Function() _uid;

  static const maxAvatarBytes = 5 * 1024 * 1024;

  String get _me {
    final id = _uid();
    if (id == null) throw StateError('Not signed in');
    return id;
  }

  Future<GroupDetails> fetch(String cid) async {
    final conv = await _client
        .from('conversations')
        .select('id,title,description,avatar_path,only_admins_post')
        .eq('id', cid)
        .single();
    final rows = await _client
        .from('conversation_members')
        .select(
            'role, profile:profiles!conversation_members_user_id_fkey(${Profile.columns})')
        .eq('conversation_id', cid);
    final members = (rows as List)
        .where((r) => r['profile'] != null)
        .map((r) => GroupMember(
              profile: Profile.fromMap(r['profile'] as Map<String, dynamic>),
              role: r['role'] as String,
            ))
        .toList()
      ..sort((a, b) {
        int rank(String r) => r == 'owner' ? 0 : (r == 'admin' ? 1 : 2);
        final c = rank(a.role).compareTo(rank(b.role));
        return c != 0
            ? c
            : a.profile.title.toLowerCase().compareTo(b.profile.title.toLowerCase());
      });
    final mine = members.where((m) => m.profile.id == _me);
    return GroupDetails(
      id: cid,
      title: (conv['title'] as String?) ?? 'Group',
      description: (conv['description'] as String?) ?? '',
      avatarPath: conv['avatar_path'] as String?,
      onlyAdminsPost: (conv['only_admins_post'] as bool?) ?? false,
      members: members,
      myRole: mine.isEmpty ? 'member' : mine.first.role,
    );
  }

  Future<String> create({
    required String title,
    String description = '',
    required List<String> memberIds,
  }) async {
    final t = title.trim();
    if (t.isEmpty) throw ArgumentError('Enter a group name.');
    if (t.length > 64) throw ArgumentError('Group name is too long.');
    if (description.length > 300) throw ArgumentError('Description is too long.');
    if (memberIds.isEmpty) throw ArgumentError('Add at least one member.');
    final id = await _client.rpc('create_group', params: {
      'p_title': t,
      'p_description': description.trim(),
      'p_members': memberIds,
    });
    return id as String;
  }

  Future<void> updateInfo(
    String cid, {
    String? title,
    String? description,
    String? avatarPath,
    bool? onlyAdminsPost,
  }) async {
    final data = <String, dynamic>{
      if (title != null) 'title': title.trim(),
      if (description != null) 'description': description.trim(),
      if (avatarPath != null) 'avatar_path': avatarPath,
      if (onlyAdminsPost != null) 'only_admins_post': onlyAdminsPost,
    };
    if (data.isEmpty) return;
    if (title != null && title.trim().isEmpty) {
      throw ArgumentError('Group name cannot be empty.');
    }
    await _client.from('conversations').update(data).eq('id', cid);
  }

  /// Group avatars go to the members-only bucket under `<conversation_id>/`.
  Future<String> uploadAvatar(String cid, Uint8List bytes, String fileName) async {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
    if (!{'jpg', 'jpeg', 'png', 'webp'}.contains(ext)) {
      throw ArgumentError('Use a JPG, PNG or WebP image.');
    }
    if (bytes.length > maxAvatarBytes) {
      throw ArgumentError('Image must be smaller than 5 MB.');
    }
    final path =
        '$cid/avatar_${DateTime.now().millisecondsSinceEpoch}_${Random.secure().nextInt(1 << 20)}.$ext';
    await _client.storage.from('chat-media').uploadBinary(path, bytes,
        fileOptions:
            FileOptions(contentType: ext == 'jpg' ? 'image/jpeg' : 'image/$ext'));
    return path;
  }

  Future<void> addMembers(String cid, List<String> userIds) async {
    if (userIds.isEmpty) return;
    await _client.from('conversation_members').insert([
      for (final u in userIds) {'conversation_id': cid, 'user_id': u},
    ]);
  }

  Future<void> removeMember(String cid, String userId) => _client
      .from('conversation_members')
      .delete()
      .eq('conversation_id', cid)
      .eq('user_id', userId);

  Future<void> leave(String cid) => removeMember(cid, _me);

  Future<void> setRole(String cid, String userId, String role) =>
      _client.rpc('set_member_role',
          params: {'cid': cid, 'target': userId, 'new_role': role});
}
