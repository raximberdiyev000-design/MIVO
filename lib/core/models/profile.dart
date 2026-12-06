/// Columns we are allowed to read from `profiles` (the phone column is
/// revoked from clients, so `select *` would fail - always list columns).
class Profile {
  const Profile({
    required this.id,
    this.username,
    this.displayName = '',
    this.bio = '',
    this.avatarPath,
  });

  static const columns = 'id,username,display_name,bio,avatar_path';

  final String id;
  final String? username;
  final String displayName;
  final String bio;
  final String? avatarPath;

  bool get isComplete =>
      username != null && username!.isNotEmpty && displayName.trim().isNotEmpty;

  String get title => displayName.trim().isNotEmpty
      ? displayName
      : (username != null ? '@$username' : 'Unknown');

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'] as String,
        username: m['username'] as String?,
        displayName: (m['display_name'] as String?) ?? '',
        bio: (m['bio'] as String?) ?? '',
        avatarPath: m['avatar_path'] as String?,
      );
}

class UserPresence {
  const UserPresence({required this.isOnline, required this.lastSeenAt});
  final bool isOnline;
  final DateTime lastSeenAt;

  factory UserPresence.fromMap(Map<String, dynamic> m) => UserPresence(
        isOnline: (m['is_online'] as bool?) ?? false,
        lastSeenAt: DateTime.parse(m['last_seen_at'] as String).toLocal(),
      );
}
