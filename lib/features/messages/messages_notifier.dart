import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/extras.dart';
import '../../core/models/message.dart';
import '../../core/repositories/media_repository.dart';
import '../../core/repositories/message_repository.dart';
import '../../core/services/supabase_providers.dart';

class MessagesState {
  const MessagesState({
    this.messages = const [],
    this.attachments = const {},
    this.reactions = const {},
    this.loading = true,
    this.loadingMore = false,
    this.hasMore = true,
    this.error,
    this.otherTyping = false,
    this.otherReadAt,
  });

  /// Eng yangisi birinchi (teskari ListView uchun).
  final List<Message> messages;

  /// message_id -> qo'shimcha
  final Map<String, MessageAttachment> attachments;

  /// message_id -> reaksiyalar
  final Map<String, List<Reaction>> reactions;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final Object? error;
  final bool otherTyping;
  final DateTime? otherReadAt;

  MessagesState copyWith({
    List<Message>? messages,
    Map<String, MessageAttachment>? attachments,
    Map<String, List<Reaction>>? reactions,
    bool? loading,
    bool? loadingMore,
    bool? hasMore,
    Object? error,
    bool clearError = false,
    bool? otherTyping,
    DateTime? otherReadAt,
  }) =>
      MessagesState(
        messages: messages ?? this.messages,
        attachments: attachments ?? this.attachments,
        reactions: reactions ?? this.reactions,
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        hasMore: hasMore ?? this.hasMore,
        error: clearError ? null : (error ?? this.error),
        otherTyping: otherTyping ?? this.otherTyping,
        otherReadAt: otherReadAt ?? this.otherReadAt,
      );

  DeliveryStatus statusOf(Message m) {
    if (otherReadAt != null && !otherReadAt!.isBefore(m.createdAt)) {
      return DeliveryStatus.read;
    }
    if (m.deliveredAt != null) return DeliveryStatus.delivered;
    return DeliveryStatus.sent;
  }
}

/// Bitta suhbat uchun realtime holat: birinchi sahifa, keyset sahifalash,
/// jonli qo'shish/tahrirlash/o'chirish, yozmoqda belgisi, o'qilganlik,
/// reaksiyalar, qo'shimchalar va ulanish tiklanganda qayta sinxronlash.
class MessagesNotifier
    extends AutoDisposeFamilyNotifier<MessagesState, String> {
  RealtimeChannel? _channel;
  Timer? _typingTimer;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _disposed = false;

  String get _cid => arg;
  MessageRepository get _repo => ref.read(messageRepositoryProvider);
  MediaRepository get _media => ref.read(mediaRepositoryProvider);
  String? get _me => ref.read(currentUserIdProvider);

  @override
  MessagesState build(String arg) {
    ref.onDispose(() {
      _disposed = true;
      _typingTimer?.cancel();
      final ch = _channel;
      if (ch != null) ref.read(supabaseClientProvider).removeChannel(ch);
    });
    Future.microtask(() {
      _subscribe();
      _loadInitial();
    });
    return const MessagesState();
  }

  // ---------- yuklash ----------

  Future<void> _loadInitial() async {
    try {
      final page = await _repo.fetchPage(_cid);
      final readAt = await _repo.fetchOtherReadAt(_cid);
      if (_disposed) return;
      state = state.copyWith(
        messages: _merge(state.messages, page),
        loading: false,
        hasMore: page.length >= MessageRepository.pageSize,
        otherReadAt: readAt,
        clearError: true,
      );
      await _hydrate(page);
      markRead();
    } catch (e) {
      if (!_disposed) state = state.copyWith(loading: false, error: e);
    }
  }

  /// Xabarlar uchun qo'shimcha va reaksiyalarni yuklaydi.
  Future<void> _hydrate(List<Message> msgs) async {
    final ids = msgs.where((m) => !m.isDeleted).map((m) => m.id).toList();
    if (ids.isEmpty) return;
    try {
      final needAtt = msgs
          .where((m) => !m.isDeleted && m.kind != 'text' && m.kind != 'system')
          .map((m) => m.id)
          .toList();
      final results = await Future.wait([
        _media.fetchAttachments(needAtt),
        _media.fetchReactions(ids),
      ]);
      if (_disposed) return;
      final atts = Map<String, MessageAttachment>.from(state.attachments);
      for (final a in results[0] as List<MessageAttachment>) {
        atts[a.messageId] = a;
      }
      final reacts = Map<String, List<Reaction>>.from(state.reactions);
      for (final id in ids) {
        reacts[id] = [];
      }
      for (final r in results[1] as List<Reaction>) {
        reacts[r.messageId]!.add(r);
      }
      state = state.copyWith(attachments: atts, reactions: reacts);
    } catch (_) {/* keyingi sinxronlashda qayta uriniladi */}
  }

  /// Ulanish qayta tiklanganda: eng yangi sahifani olib, dublikatsiz qo'shamiz.
  Future<void> _resync() async {
    try {
      final page = await _repo.fetchPage(_cid);
      final readAt = await _repo.fetchOtherReadAt(_cid);
      if (_disposed) return;
      state = state.copyWith(
        messages: _merge(state.messages, page),
        otherReadAt: readAt,
      );
      await _hydrate(page);
      markRead();
    } catch (_) {}
  }

  Future<void> retry() async {
    state = state.copyWith(loading: true, clearError: true);
    await _loadInitial();
  }

  Future<void> loadMore() async {
    if (state.loadingMore || !state.hasMore || state.messages.isEmpty) return;
    state = state.copyWith(loadingMore: true);
    try {
      final page = await _repo.fetchPage(_cid, before: state.messages.last);
      if (_disposed) return;
      state = state.copyWith(
        messages: _merge(state.messages, page),
        loadingMore: false,
        hasMore: page.length >= MessageRepository.pageSize,
      );
      await _hydrate(page);
    } catch (_) {
      if (!_disposed) state = state.copyWith(loadingMore: false);
    }
  }

  /// id bo'yicha birlashtirish (mavjudini almashtiradi), eng yangisi birinchi.
  /// Realtime, yuborish va qayta yuklash o'rtasidagi dublikatlarning oldini oladi.
  List<Message> _merge(List<Message> current, List<Message> incoming) {
    final byId = {for (final m in current) m.id: m};
    for (final m in incoming) {
      byId[m.id] = m;
    }
    return byId.values.toList()
      ..sort((a, b) {
        final c = b.createdAt.compareTo(a.createdAt);
        return c != 0 ? c : b.id.compareTo(a.id);
      });
  }

  void _upsert(Message m) {
    if (_disposed) return;
    state = state.copyWith(messages: _merge(state.messages, [m]));
  }

  // ---------- realtime ----------

  void _subscribe() {
    if (_disposed) return;
    final client = ref.read(supabaseClientProvider);
    var wasSubscribed = false;
    final filter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'conversation_id',
      value: _cid,
    );

    _channel = client
        .channel('chat:$_cid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: filter,
          callback: (p) {
            final m = Message.fromMap(p.newRecord);
            _upsert(m);
            if (m.kind != 'text' && m.kind != 'system') {
              // Qo'shimcha keyinroq keladi; kechiksa shu yerda ham olamiz.
              Future.delayed(const Duration(seconds: 1), () => _hydrate([m]));
            }
            if (m.senderId != _me) markRead();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          filter: filter,
          callback: (p) => _upsert(Message.fromMap(p.newRecord)),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'message_attachments',
          callback: (p) {
            final a = MessageAttachment.fromMap(p.newRecord);
            if (_disposed) return;
            if (!state.messages.any((m) => m.id == a.messageId)) return;
            state = state.copyWith(
                attachments: {...state.attachments, a.messageId: a});
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'message_reactions',
          callback: (p) => _applyReaction(Reaction.fromMap(p.newRecord), true),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'message_reactions',
          callback: (p) {
            // DELETE hodisasida faqat birlamchi kalit maydonlari kafolatlanadi.
            final old = p.oldRecord;
            if (old['message_id'] == null || old['user_id'] == null) {
              _hydrate(state.messages.take(40).toList());
              return;
            }
            _applyReaction(
              Reaction(
                messageId: old['message_id'] as String,
                userId: old['user_id'] as String,
                emoji: (old['emoji'] as String?) ?? '',
              ),
              false,
            );
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversation_members',
          filter: filter,
          callback: (p) {
            if (p.newRecord['user_id'] == _me) return;
            final raw = p.newRecord['last_read_at'] as String?;
            if (raw != null && !_disposed) {
              state = state.copyWith(otherReadAt: DateTime.parse(raw).toLocal());
            }
          },
        )
        .onBroadcast(
          event: 'typing',
          callback: (payload) {
            final data = (payload['payload'] as Map?) ?? payload;
            if (data['user_id'] == _me || _disposed) return;
            state = state.copyWith(otherTyping: true);
            _typingTimer?.cancel();
            _typingTimer = Timer(const Duration(seconds: 4), () {
              if (!_disposed) state = state.copyWith(otherTyping: false);
            });
          },
        )
        .subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        if (wasSubscribed) _resync();
        wasSubscribed = true;
      }
    });
  }

  void _applyReaction(Reaction r, bool added) {
    if (_disposed) return;
    if (!state.messages.any((m) => m.id == r.messageId)) return;
    final list = [...(state.reactions[r.messageId] ?? const <Reaction>[])];
    list.removeWhere((x) =>
        x.userId == r.userId && (x.emoji == r.emoji || r.emoji.isEmpty));
    if (added) list.add(r);
    state = state.copyWith(reactions: {...state.reactions, r.messageId: list});
  }

  /// "Yozmoqda..." belgisi (har 2 soniyada bir martadan ko'p emas).
  void notifyTyping() {
    final now = DateTime.now();
    if (now.difference(_lastTypingSent) < const Duration(seconds: 2)) return;
    _lastTypingSent = now;
    _channel?.sendBroadcastMessage(event: 'typing', payload: {'user_id': _me});
  }

  /// Suhbatni o'qilgan deb belgilaydi (faqat ilova ochiq bo'lganda).
  void markRead() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    _repo.markRead(_cid).catchError((_) {});
  }

  // ---------- amallar (xatoda exception tashlaydi; UI xabar ko'rsatadi) ----------

  Future<void> send(String body, {String? replyToId}) async {
    final m = await _repo.sendText(_cid, body, replyToId: replyToId);
    _upsert(m);
  }

  Future<void> sendMedia({
    required Uint8List bytes,
    required String fileName,
    String? kind,
    int? durationMs,
    int? width,
    int? height,
    String? caption,
    String? replyToId,
  }) async {
    final m = await _media.sendMedia(
      conversationId: _cid,
      bytes: bytes,
      fileName: fileName,
      kind: kind,
      durationMs: durationMs,
      width: width,
      height: height,
      caption: caption,
      replyToId: replyToId,
    );
    _upsert(m);
    await _hydrate([m]);
  }

  Future<void> edit(String id, String body) async {
    _upsert(await _repo.edit(id, body));
  }

  Future<void> delete(String id) async {
    _upsert(await _repo.softDelete(id));
  }

  /// Reaksiyani almashtirish: bor bo'lsa olib tashlaydi, yo'q bo'lsa qo'shadi.
  Future<void> toggleReaction(String messageId, String emoji) async {
    final me = _me;
    if (me == null) return;
    final has = (state.reactions[messageId] ?? const <Reaction>[])
        .any((r) => r.userId == me && r.emoji == emoji);
    // Optimistik yangilash, xatoda qaytarish.
    final r = Reaction(messageId: messageId, userId: me, emoji: emoji);
    _applyReaction(r, !has);
    try {
      if (has) {
        await _media.removeReaction(messageId, emoji);
      } else {
        await _media.addReaction(messageId, emoji);
      }
    } catch (e) {
      _applyReaction(r, has);
      rethrow;
    }
  }
}

final messagesProvider = NotifierProvider.autoDispose
    .family<MessagesNotifier, MessagesState, String>(MessagesNotifier.new);
