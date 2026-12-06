import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/profile.dart';
import '../services/supabase_providers.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(
    ref.watch(supabaseClientProvider),
    () => ref.read(currentUserIdProvider),
  ),
);

/// Profile of the signed-in user. Null when signed out.
final myProfileProvider = FutureProvider<Profile?>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return null;
  return ref.read(profileRepositoryProvider).fetchMine();
});

final presenceProvider =
    StreamProvider.autoDispose.family<UserPresence?, String>((ref, userId) {
  return ref
      .watch(supabaseClientProvider)
      .from('user_presence')
      .stream(primaryKey: ['user_id'])
      .eq('user_id', userId)
      .map((rows) => rows.isEmpty ? null : UserPresence.fromMap(rows.first));
});

/// Any user's public profile by id (name, username, bio, avatar path).
final profileByIdProvider =
    FutureProvider.autoDispose.family<Profile?, String>((ref, id) {
  return ref.read(profileRepositoryProvider).fetchById(id);
});

class ProfileRepository {
  ProfileRepository(this._client, this._uid);
  final SupabaseClient _client;
  final String? Function() _uid;

  static const maxAvatarBytes = 5 * 1024 * 1024;
  static const _allowedExt = {'jpg', 'jpeg', 'png', 'webp'};

  String get _me {
    final id = _uid();
    if (id == null) throw StateError('Not signed in');
    return id;
  }

  Future<Profile?> fetchMine() async {
    final row = await _client
        .from('profiles')
        .select(Profile.columns)
        .eq('id', _me)
        .maybeSingle();
    return row == null ? null : Profile.fromMap(row);
  }

  Future<Profile?> fetchById(String id) async {
    final row = await _client
        .from('profiles')
        .select(Profile.columns)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Profile.fromMap(row);
  }

  /// True if [username] is free (or already belongs to the current user).
  /// The UNIQUE constraint in the database remains the final authority.
  Future<bool> isUsernameAvailable(String username) async {
    final row = await _client
        .from('profiles')
        .select('id')
        .eq('username', username.toLowerCase())
        .maybeSingle();
    return row == null || row['id'] == _me;
  }

  Future<Profile> save({
    required String displayName,
    required String username,
    required String bio,
    String? avatarPath,
  }) async {
    final data = <String, dynamic>{
      'id': _me,
      'display_name': displayName.trim(),
      'username': username.trim().toLowerCase(),
      'bio': bio.trim(),
      if (avatarPath != null) 'avatar_path': avatarPath,
    };
    final row = await _client
        .from('profiles')
        .upsert(data)
        .select(Profile.columns)
        .single();
    return Profile.fromMap(row);
  }

  /// Validates and uploads an avatar to the private `avatars` bucket under
  /// `<user_id>/`. Returns the storage path to save on the profile.
  Future<String> uploadAvatar(Uint8List bytes, String fileName) async {
    final ext = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';
    if (!_allowedExt.contains(ext)) {
      throw ArgumentError('Use a JPG, PNG or WebP image.');
    }
    if (bytes.length > maxAvatarBytes) {
      throw ArgumentError('Image must be smaller than 5 MB.');
    }
    final path = '$_me/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _client.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: ext == 'jpg' ? 'image/jpeg' : 'image/$ext',
          ),
        );
    return path;
  }

  Future<String?> signedAvatarUrl(String path) =>
      _client.storage.from('avatars').createSignedUrl(path, 3600);

  Future<List<Profile>> search(String query) async {
    final q = query
        .trim()
        .replaceFirst(RegExp(r'^@'), '')
        .replaceAll(RegExp(r'[%,()*\\]'), '');
    if (q.length < 2) return [];
    final rows = await _client
        .from('profiles')
        .select(Profile.columns)
        .or('username.ilike.%$q%,display_name.ilike.%$q%')
        .neq('id', _me)
        .not('username', 'is', null)
        .limit(20);
    return (rows as List)
        .map((r) => Profile.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> setOnline(bool online) async {
    await _client.from('user_presence').upsert({
      'user_id': _me,
      'is_online': online,
      'last_seen_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}
