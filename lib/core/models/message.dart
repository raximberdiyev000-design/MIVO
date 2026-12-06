enum DeliveryStatus { sent, delivered, read }

class Message {
  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.kind,
    required this.body,
    required this.createdAt,
    this.replyToId,
    this.editedAt,
    this.deletedAt,
    this.deliveredAt,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String kind;
  final String body;
  final String? replyToId;
  final DateTime createdAt;
  final DateTime? editedAt;
  final DateTime? deletedAt;
  final DateTime? deliveredAt;

  bool get isDeleted => deletedAt != null;

  factory Message.fromMap(Map<String, dynamic> m) {
    DateTime? d(String k) =>
        m[k] == null ? null : DateTime.parse(m[k] as String).toLocal();
    return Message(
      id: m['id'] as String,
      conversationId: m['conversation_id'] as String,
      senderId: m['sender_id'] as String,
      kind: (m['kind'] as String?) ?? 'text',
      body: (m['body'] as String?) ?? '',
      replyToId: m['reply_to_id'] as String?,
      createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      editedAt: d('edited_at'),
      deletedAt: d('deleted_at'),
      deliveredAt: d('delivered_at'),
    );
  }
}
