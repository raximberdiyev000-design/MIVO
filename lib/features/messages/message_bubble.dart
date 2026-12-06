import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/extras.dart';
import '../../core/models/message.dart';
import 'media/attachment_view.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.status,
    this.attachment,
    this.reactions = const [],
    this.myId,
    this.senderName,
    this.replyTo,
    this.onLongPress,
    this.onReactionTap,
    this.showTail = true,
    this.showName = true,
  });

  /// Telegram'dagi kabi: ketma-ket xabarlarda faqat oxirgisida "dum" burchagi bor.
  final bool showTail;

  /// Guruhda yuboruvchi nomi faqat guruhning birinchi xabarida ko'rsatiladi.
  final bool showName;

  final Message message;
  final bool isMine;
  final DeliveryStatus status;
  final MessageAttachment? attachment;
  final List<Reaction> reactions;
  final String? myId;

  /// Guruh suhbatida boshqa a'zoning nomi.
  final String? senderName;
  final Message? replyTo;
  final VoidCallback? onLongPress;
  final void Function(String emoji)? onReactionTap;

  bool get _isMedia =>
      message.kind != 'text' && message.kind != 'system' && !message.isDeleted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = isMine ? scheme.primary : scheme.surfaceContainerHighest;
    final fg = isMine ? scheme.onPrimary : scheme.onSurface;
    final sub = fg.withValues(alpha: 0.7);

    final radius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(isMine || !showTail ? 18 : 4),
      bottomRight: Radius.circular(isMine && showTail ? 4 : 18),
    );

    // Reaksiyalarni emoji bo'yicha guruhlash.
    final grouped = <String, List<Reaction>>{};
    for (final r in reactions) {
      grouped.putIfAbsent(r.emoji, () => []).add(r);
    }

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints:
            BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        margin: EdgeInsets.fromLTRB(12, 1, 12, showTail ? 5 : 1),
        child: Column(
          crossAxisAlignment:
              isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onLongPress: message.isDeleted ? null : onLongPress,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                decoration: BoxDecoration(color: bg, borderRadius: radius),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (senderName != null && !isMine && showName)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(senderName!,
                            style: TextStyle(
                                color: scheme.primary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13)),
                      ),
                    if (replyTo != null && !message.isDeleted)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                        decoration: BoxDecoration(
                          color: fg.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border(left: BorderSide(color: fg, width: 3)),
                        ),
                        child: Text(
                          replyTo!.isDeleted
                              ? 'Message deleted'
                              : (replyTo!.body.isEmpty
                                  ? _kindLabel(replyTo!.kind)
                                  : replyTo!.body),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: sub, fontSize: 13),
                        ),
                      ),
                    if (_isMedia)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: AttachmentView(
                          kind: message.kind,
                          attachment: attachment,
                          foreground: fg,
                        ),
                      ),
                    if (message.isDeleted)
                      Text('Message deleted',
                          style: TextStyle(
                              color: sub,
                              fontStyle: FontStyle.italic,
                              fontSize: 16))
                    else if (message.body.isNotEmpty)
                      Text(message.body,
                          style: TextStyle(color: fg, fontSize: 16, height: 1.3)),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (message.editedAt != null && !message.isDeleted)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Text('edited',
                                style: TextStyle(color: sub, fontSize: 11)),
                          ),
                        Text(DateFormat.Hm().format(message.createdAt),
                            style: TextStyle(color: sub, fontSize: 11)),
                        if (isMine) ...[
                          const SizedBox(width: 4),
                          Icon(
                            status == DeliveryStatus.sent
                                ? Icons.done_rounded
                                : Icons.done_all_rounded,
                            size: 16,
                            color: status == DeliveryStatus.read
                                ? const Color(0xFF7FE3FF)
                                : sub,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (grouped.isNotEmpty && !message.isDeleted)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final e in grouped.entries)
                      GestureDetector(
                        onTap: () => onReactionTap?.call(e.key),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: e.value.any((r) => r.userId == myId)
                                ? scheme.primary.withValues(alpha: 0.2)
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: e.value.any((r) => r.userId == myId)
                                  ? scheme.primary
                                  : Colors.transparent,
                            ),
                          ),
                          child: Text(
                            e.value.length > 1
                                ? '${e.key} ${e.value.length}'
                                : e.key,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _kindLabel(String kind) {
    switch (kind) {
      case 'image':
        return 'Photo';
      case 'video':
        return 'Video';
      case 'voice':
        return 'Voice message';
      case 'file':
        return 'File';
      default:
        return '';
    }
  }
}
