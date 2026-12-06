import 'profile.dart';

class ContactEntry {
  const ContactEntry({required this.profile, this.nickname});
  final Profile profile;
  final String? nickname;

  String get displayName =>
      (nickname ?? '').trim().isNotEmpty ? nickname! : profile.title;
}

class MessageAttachment {
  const MessageAttachment({
    required this.id,
    required this.messageId,
    required this.storagePath,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    this.durationMs,
    this.width,
    this.height,
  });

  final String id;
  final String messageId;
  final String storagePath;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final int? durationMs;
  final int? width;
  final int? height;

  factory MessageAttachment.fromMap(Map<String, dynamic> m) => MessageAttachment(
        id: m['id'] as String,
        messageId: m['message_id'] as String,
        storagePath: m['storage_path'] as String,
        fileName: m['file_name'] as String,
        mimeType: m['mime_type'] as String,
        sizeBytes: (m['size_bytes'] as num).toInt(),
        durationMs: (m['duration_ms'] as num?)?.toInt(),
        width: (m['width'] as num?)?.toInt(),
        height: (m['height'] as num?)?.toInt(),
      );
}

class Reaction {
  const Reaction(
      {required this.messageId, required this.userId, required this.emoji});
  final String messageId;
  final String userId;
  final String emoji;

  factory Reaction.fromMap(Map<String, dynamic> m) => Reaction(
        messageId: m['message_id'] as String,
        userId: m['user_id'] as String,
        emoji: m['emoji'] as String,
      );

  @override
  bool operator ==(Object other) =>
      other is Reaction &&
      other.messageId == messageId &&
      other.userId == userId &&
      other.emoji == emoji;

  @override
  int get hashCode => Object.hash(messageId, userId, emoji);
}

class GroupMember {
  const GroupMember({required this.profile, required this.role});
  final Profile profile;
  final String role; // owner | admin | member

  bool get isOwner => role == 'owner';
  bool get isAdmin => role == 'owner' || role == 'admin';
}

class GroupDetails {
  const GroupDetails({
    required this.id,
    required this.title,
    required this.description,
    required this.avatarPath,
    required this.onlyAdminsPost,
    required this.members,
    required this.myRole,
  });

  final String id;
  final String title;
  final String description;
  final String? avatarPath;
  final bool onlyAdminsPost;
  final List<GroupMember> members;
  final String myRole;

  bool get iAmAdmin => myRole == 'owner' || myRole == 'admin';
  bool get iAmOwner => myRole == 'owner';
  bool get canPost => !onlyAdminsPost || iAmAdmin;

  Map<String, Profile> get profilesById =>
      {for (final m in members) m.profile.id: m.profile};
}

class UserSettings {
  const UserSettings({
    this.showOnline = true,
    this.photoVisibility = 'everyone',
    this.notificationsEnabled = true,
    this.pushPreview = true,
    this.language = 'en',
  });

  final bool showOnline;
  final String photoVisibility; // everyone | contacts | nobody
  final bool notificationsEnabled;
  final bool pushPreview;
  final String language;

  UserSettings copyWith({
    bool? showOnline,
    String? photoVisibility,
    bool? notificationsEnabled,
    bool? pushPreview,
    String? language,
  }) =>
      UserSettings(
        showOnline: showOnline ?? this.showOnline,
        photoVisibility: photoVisibility ?? this.photoVisibility,
        notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
        pushPreview: pushPreview ?? this.pushPreview,
        language: language ?? this.language,
      );

  static const columns =
      'show_online,photo_visibility,notifications_enabled,push_preview,language';

  factory UserSettings.fromMap(Map<String, dynamic> m) => UserSettings(
        showOnline: (m['show_online'] as bool?) ?? true,
        photoVisibility: (m['photo_visibility'] as String?) ?? 'everyone',
        notificationsEnabled: (m['notifications_enabled'] as bool?) ?? true,
        pushPreview: (m['push_preview'] as bool?) ?? true,
        language: (m['language'] as String?) ?? 'en',
      );
}
