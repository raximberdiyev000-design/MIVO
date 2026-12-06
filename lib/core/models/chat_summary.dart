/// One row of the chat list (result of the `get_chat_list` RPC).
class ChatSummary {
  const ChatSummary({
    required this.conversationId,
    required this.type,
    this.groupTitle,
    this.groupAvatarPath,
    this.otherUserId,
    this.otherUsername,
    this.otherDisplayName,
    this.otherAvatarPath,
    this.lastMessageBody,
    this.lastMessageKind,
    this.lastMessageSenderId,
    this.lastMessageAt,
    this.lastMessageDeleted = false,
    this.unread = 0,
    this.isPinned = false,
    this.isArchived = false,
    this.isMuted = false,
  });

  final String conversationId;
  final String type;
  final String? groupTitle;
  final String? groupAvatarPath;
  final String? otherUserId;
  final String? otherUsername;
  final String? otherDisplayName;
  final String? otherAvatarPath;
  final String? lastMessageBody;
  final String? lastMessageKind;
  final String? lastMessageSenderId;
  final DateTime? lastMessageAt;
  final bool lastMessageDeleted;
  final int unread;
  final bool isPinned;
  final bool isArchived;
  final bool isMuted;

  bool get isPrivate => type == 'private';

  String get title {
    if (!isPrivate) return groupTitle ?? 'Group';
    if ((otherDisplayName ?? '').trim().isNotEmpty) return otherDisplayName!;
    if (otherUsername != null) return '@$otherUsername';
    return 'Unknown user';
  }

  String? get avatarPath => isPrivate ? otherAvatarPath : groupAvatarPath;

  /// Group avatars live in the members-only `chat-media` bucket.
  String get avatarBucket => isPrivate ? 'avatars' : 'chat-media';

  String preview(String? myId) {
    if (lastMessageAt == null || lastMessageKind == null) {
      return 'No messages yet';
    }
    if (lastMessageDeleted) return 'Message deleted';
    final prefix = lastMessageSenderId == myId ? 'You: ' : '';
    switch (lastMessageKind) {
      case 'image':
        return '${prefix}Photo';
      case 'video':
        return '${prefix}Video';
      case 'file':
        return '${prefix}File';
      case 'voice':
        return '${prefix}Voice message';
      default:
        return '$prefix${(lastMessageBody ?? '').replaceAll('\n', ' ')}';
    }
  }

  factory ChatSummary.fromMap(Map<String, dynamic> m) => ChatSummary(
        conversationId: m['conversation_id'] as String,
        type: m['type'] as String,
        groupTitle: m['title'] as String?,
        groupAvatarPath: m['avatar_path'] as String?,
        otherUserId: m['other_user_id'] as String?,
        otherUsername: m['other_username'] as String?,
        otherDisplayName: m['other_display_name'] as String?,
        otherAvatarPath: m['other_avatar_path'] as String?,
        lastMessageBody: m['last_message_body'] as String?,
        lastMessageKind: m['last_message_kind'] as String?,
        lastMessageSenderId: m['last_message_sender'] as String?,
        lastMessageAt: m['last_message_id'] == null
            ? null
            : DateTime.parse(m['last_message_at'] as String).toLocal(),
        lastMessageDeleted: (m['last_message_deleted'] as bool?) ?? false,
        unread: (m['unread'] as num?)?.toInt() ?? 0,
        isPinned: (m['is_pinned'] as bool?) ?? false,
        isArchived: (m['is_archived'] as bool?) ?? false,
        isMuted: (m['is_muted'] as bool?) ?? false,
      );
}
