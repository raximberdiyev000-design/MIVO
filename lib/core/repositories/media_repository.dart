import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/extras.dart';
import '../models/message.dart';
import '../services/supabase_providers.dart';

final mediaRepositoryProvider = Provider<MediaRepository>(
  (ref) => MediaRepository(
    ref.watch(supabaseClientProvider),
    () => ref.read(currentUserIdProvider),
  ),
);

class MediaRepository {
  MediaRepository(this._client, this._uid);
  final SupabaseClient _client;
  final String? Function() _uid;

  static const maxBytes = 50 * 1024 * 1024;

  /// Server (bucket) ham shu ro'yxat bilan cheklangan; bu yerda tezkor tekshiruv.
  static const allowedMimes = {
    'image/jpeg', 'image/png', 'image/webp', 'image/gif',
    'video/mp4', 'video/quicktime', 'video/webm',
    'audio/mp4', 'audio/aac', 'audio/mpeg', 'audio/ogg', 'audio/webm',
    'audio/x-m4a',
    'application/pdf', 'application/zip', 'text/plain', 'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  };

  String get _me {
    final id = _uid();
    if (id == null) throw StateError('Not signed in');
    return id;
  }

  static String kindForMime(String mime) {
    if (mime.startsWith('image/')) return 'image';
    if (mime.startsWith('video/')) return 'video';
    if (mime.startsWith('audio/')) return 'voice';
    return 'file';
  }

  /// Fayl nomi va baytlarini tekshiradi, yuklaydi va xabarni yaratadi.
  /// [kind] berilmasa MIME turiga qarab aniqlanadi (ovoz uchun 'voice' bering).
  Future<Message> sendMedia({
    required String conversationId,
    required Uint8List bytes,
    required String fileName,
    String? kind,
    int? durationMs,
    int? width,
    int? height,
    String? caption,
    String? replyToId,
  }) async {
    if (bytes.isEmpty) throw ArgumentError('The file is empty.');
    if (bytes.length > maxBytes) {
      throw ArgumentError('File must be smaller than 50 MB.');
    }
    final mime =
        lookupMimeType(fileName, headerBytes: bytes.take(16).toList()) ??
            'application/octet-stream';
    if (!allowedMimes.contains(mime)) {
      throw ArgumentError('This file type ($mime) is not supported.');
    }
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'bin';
    final safeExt = ext.replaceAll(RegExp(r'[^a-z0-9]'), '');
    final path =
        '$conversationId/${_me}_${DateTime.now().millisecondsSinceEpoch}_${Random.secure().nextInt(1 << 30)}.$safeExt';

    await _client.storage.from('chat-media').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mime),
        );

    try {
      final row = await _client.rpc('send_media_message', params: {
        'p_cid': conversationId,
        'p_kind': kind ?? kindForMime(mime),
        'p_path': path,
        'p_name': fileName,
        'p_mime': mime,
        'p_size': bytes.length,
        'p_duration': durationMs,
        'p_width': width,
        'p_height': height,
        'p_body': caption,
        'p_reply': replyToId,
      });
      return Message.fromMap(row as Map<String, dynamic>);
    } catch (e) {
      // Xabar yaratilmadi (masalan, bloklangan): yuklangan faylni tozalaymiz.
      try {
        await _client.storage.from('chat-media').remove([path]);
      } catch (_) {}
      rethrow;
    }
  }

  // ---------- qo'shimchalar ----------

  Future<List<MessageAttachment>> fetchAttachments(List<String> messageIds) async {
    if (messageIds.isEmpty) return [];
    final rows = await _client
        .from('message_attachments')
        .select()
        .inFilter('message_id', messageIds);
    return (rows as List)
        .map((r) => MessageAttachment.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  // ---------- reaksiyalar ----------

  Future<List<Reaction>> fetchReactions(List<String> messageIds) async {
    if (messageIds.isEmpty) return [];
    final rows = await _client
        .from('message_reactions')
        .select('message_id,user_id,emoji')
        .inFilter('message_id', messageIds);
    return (rows as List)
        .map((r) => Reaction.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  Future<void> addReaction(String messageId, String emoji) =>
      _client.from('message_reactions').upsert(
          {'message_id': messageId, 'user_id': _me, 'emoji': emoji});

  Future<void> removeReaction(String messageId, String emoji) => _client
      .from('message_reactions')
      .delete()
      .eq('message_id', messageId)
      .eq('user_id', _me)
      .eq('emoji', emoji);
}
