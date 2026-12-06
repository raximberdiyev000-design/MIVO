import 'dart:typed_data';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/models/extras.dart';
import '../../core/models/message.dart';
import '../../core/models/profile.dart';
import '../../core/navigation/app_router.dart';
import '../../core/repositories/contacts_repository.dart';
import '../../core/repositories/group_repository.dart';
import '../../core/repositories/profile_repository.dart';
import '../../core/services/supabase_providers.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/user_avatar.dart';
import '../chats/chat_list_provider.dart';
import '../profile/report_dialog.dart';
import 'media/voice_recorder_bar.dart';
import 'message_bubble.dart';
import 'messages_notifier.dart';

const _quickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.chatId});
  final String chatId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Message? _replyTo;
  Message? _editing;
  bool _sending = false;
  bool _uploading = false;
  bool _recording = false;
  bool _showEmoji = false;
  bool _showJump = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _input.addListener(() {
      if (mounted) setState(() {});
    });
    _focus.addListener(() {
      if (_focus.hasFocus && _showEmoji) setState(() => _showEmoji = false);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(messagesProvider(widget.chatId).notifier).markRead();
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    // Ro'yxat teskari: pixels == 0 eng yangi xabar.
    final far = pos.pixels > 400;
    if (far != _showJump) setState(() => _showJump = far);
    if (pos.pixels >= pos.maxScrollExtent - 300) {
      ref.read(messagesProvider(widget.chatId).notifier).loadMore();
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _scrollToLatest() {
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  // ---------- matn yuborish / tahrirlash ----------

  Future<void> _submit() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final notifier = ref.read(messagesProvider(widget.chatId).notifier);
    setState(() => _sending = true);
    try {
      if (_editing != null) {
        await notifier.edit(_editing!.id, text);
      } else {
        await notifier.send(text, replyToId: _replyTo?.id);
      }
      if (!mounted) return;
      _input.clear();
      setState(() {
        _replyTo = null;
        _editing = null;
      });
      _scrollToLatest();
    } catch (e) {
      _snack(describeError(e)); // matn saqlanadi, qayta urinish mumkin
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ---------- media ----------

  Future<void> _attach() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_rounded),
              title: const Text('Photo'),
              onTap: () => Navigator.pop(c, 'photo')),
          ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Camera'),
              onTap: () => Navigator.pop(c, 'camera')),
          ListTile(
              leading: const Icon(Icons.videocam_rounded),
              title: const Text('Video'),
              onTap: () => Navigator.pop(c, 'video')),
          ListTile(
              leading: const Icon(Icons.insert_drive_file_rounded),
              title: const Text('File'),
              onTap: () => Navigator.pop(c, 'file')),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      switch (choice) {
        case 'photo':
          await _sendPickedImage(ImageSource.gallery);
        case 'camera':
          await _sendPickedImage(ImageSource.camera);
        case 'video':
          final v = await ImagePicker().pickVideo(
              source: ImageSource.gallery,
              maxDuration: const Duration(minutes: 10));
          if (v == null) return;
          await _upload(await v.readAsBytes(), v.name);
        case 'file':
          final r = await FilePicker.platform
              .pickFiles(withData: true, allowMultiple: false);
          final f = r?.files.single;
          if (f == null) return;
          if (f.bytes == null) {
            _snack('Could not read the selected file.');
            return;
          }
          await _upload(f.bytes!, f.name);
      }
    } catch (e) {
      _snack(describeError(e));
    }
  }

  Future<void> _sendPickedImage(ImageSource source) async {
    final f = await ImagePicker().pickImage(
        source: source, maxWidth: 2048, maxHeight: 2048, imageQuality: 85);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    int? w, h;
    try {
      final img = await decodeImageFromList(bytes);
      w = img.width;
      h = img.height;
      img.dispose();
    } catch (_) {}
    await _upload(bytes, f.name, width: w, height: h);
  }

  Future<void> _upload(Uint8List bytes, String name,
      {int? width, int? height}) async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      await ref.read(messagesProvider(widget.chatId).notifier).sendMedia(
            bytes: bytes,
            fileName: name,
            width: width,
            height: height,
            replyToId: _replyTo?.id,
          );
      if (mounted) setState(() => _replyTo = null);
      _scrollToLatest();
    } catch (e) {
      _snack(describeError(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _sendVoice(Uint8List bytes, int durationMs) async {
    await ref.read(messagesProvider(widget.chatId).notifier).sendMedia(
          bytes: bytes,
          fileName: 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
          kind: 'voice',
          durationMs: durationMs,
          replyToId: _replyTo?.id,
        );
    if (mounted) setState(() => _replyTo = null);
    _scrollToLatest();
  }

  // ---------- xabar amallari ----------

  Future<void> _messageActions(Message m, bool mine) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final e in _quickReactions)
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.pop(c, 'react:$e'),
                    child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(e, style: const TextStyle(fontSize: 26))),
                  ),
                IconButton(
                  tooltip: 'More emoji',
                  icon: const Icon(Icons.add_reaction_outlined),
                  onPressed: () => Navigator.pop(c, 'react_more'),
                ),
              ],
            ),
          ),
          const Divider(height: 8),
          ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: const Text('Reply'),
              onTap: () => Navigator.pop(c, 'reply')),
          if (m.body.isNotEmpty)
            ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy'),
                onTap: () => Navigator.pop(c, 'copy')),
          if (mine && m.kind == 'text')
            ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: const Text('Edit'),
                onTap: () => Navigator.pop(c, 'edit')),
          if (mine)
            ListTile(
              leading:
                  Icon(Icons.delete_rounded, color: Theme.of(c).colorScheme.error),
              title: Text('Delete for everyone',
                  style: TextStyle(color: Theme.of(c).colorScheme.error)),
              onTap: () => Navigator.pop(c, 'delete'),
            ),
          if (!mine)
            ListTile(
              leading:
                  Icon(Icons.flag_rounded, color: Theme.of(c).colorScheme.error),
              title: Text('Report message',
                  style: TextStyle(color: Theme.of(c).colorScheme.error)),
              onTap: () => Navigator.pop(c, 'report'),
            ),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    final notifier = ref.read(messagesProvider(widget.chatId).notifier);

    if (action.startsWith('react:')) {
      await _react(m.id, action.substring(6));
      return;
    }
    switch (action) {
      case 'react_more':
        final emoji = await _pickEmoji();
        if (emoji != null) await _react(m.id, emoji);
      case 'reply':
        setState(() {
          _replyTo = m;
          _editing = null;
        });
        _focus.requestFocus();
      case 'copy':
        await Clipboard.setData(ClipboardData(text: m.body));
        _snack('Copied');
      case 'edit':
        setState(() {
          _editing = m;
          _replyTo = null;
          _input.text = m.body;
          _input.selection = TextSelection.collapsed(offset: m.body.length);
        });
        _focus.requestFocus();
      case 'delete':
        try {
          await notifier.delete(m.id);
        } catch (e) {
          _snack(describeError(e));
        }
      case 'report':
        final reason = await askReportReason(context, title: 'Report message');
        if (reason == null) return;
        try {
          await ref
              .read(contactsRepositoryProvider)
              .reportMessage(m.id, m.senderId, reason);
          _snack('Report sent. Thank you.');
        } catch (e) {
          _snack(describeError(e));
        }
    }
  }

  Future<void> _react(String messageId, String emoji) async {
    try {
      await ref
          .read(messagesProvider(widget.chatId).notifier)
          .toggleReaction(messageId, emoji);
    } catch (e) {
      _snack(describeError(e));
    }
  }

  Future<String?> _pickEmoji() {
    return showModalBottomSheet<String>(
      context: context,
      builder: (c) => SizedBox(
        height: 320,
        child: EmojiPicker(
          onEmojiSelected: (_, emoji) => Navigator.pop(c, emoji.emoji),
          config: const Config(height: 320),
        ),
      ),
    );
  }

  void _toggleEmojiPanel() {
    if (_showEmoji) {
      setState(() => _showEmoji = false);
      _focus.requestFocus();
    } else {
      _focus.unfocus();
      setState(() => _showEmoji = true);
    }
  }

  String _subtitle(bool typing, ChatKind kind, GroupDetails? group,
      AsyncValue<Presence?> presence) {
    if (typing) return 'typing...';
    if (kind == ChatKind.group) {
      return group == null ? '' : '${group.members.length} members';
    }
    final p = presence.valueOrNull;
    if (p == null) return '';
    return p.isOnline ? 'online' : formatLastSeen(p.lastSeenAt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final myId = ref.watch(currentUserIdProvider);
    final info = ref.watch(chatInfoProvider(widget.chatId)).valueOrNull;
    final state = ref.watch(messagesProvider(widget.chatId));

    final kind = info == null
        ? ChatKind.unknown
        : (info.isPrivate ? ChatKind.private : ChatKind.group);
    final group = kind == ChatKind.group
        ? ref.watch(groupProvider(widget.chatId)).valueOrNull
        : null;
    final presence = (kind == ChatKind.private && info?.otherUserId != null)
        ? ref.watch(presenceProvider(info!.otherUserId!))
        : const AsyncValue<Presence?>.data(null);

    final byId = {for (final m in state.messages) m.id: m};
    final names = group?.profilesById ?? const <String, Profile>{};
    final title = info?.title ?? 'Chat';
    final canPost = group?.canPost ?? true;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        leading: BackButton(onPressed: () {
          ref.read(chatListProvider.notifier).refresh();
          context.pop();
        }),
        title: InkWell(
          onTap: info == null
              ? null
              : () => kind == ChatKind.group
                  ? context.push(Routes.groupInfo(widget.chatId))
                  : context.push(Routes.user(info.otherUserId!)),
          child: Row(
            children: [
              UserAvatar(
                  name: title,
                  avatarPath: info?.avatarPath,
                  bucket: info?.avatarBucket ?? 'avatars',
                  radius: 19),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium),
                    Text(
                      _subtitle(state.otherTyping, kind, group, presence),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: state.otherTyping
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Voice call (coming soon)',
            icon: const Icon(Icons.call_outlined),
            onPressed: () => _snack('Voice calls are a future feature.'),
          ),
          IconButton(
            tooltip: 'Video call (coming soon)',
            icon: const Icon(Icons.videocam_outlined),
            onPressed: () => _snack('Video calls are a future feature.'),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_uploading) const LinearProgressIndicator(),
          Expanded(
            child: Stack(
              children: [
                if (state.loading)
                  const Center(child: CircularProgressIndicator())
                else if (state.error != null && state.messages.isEmpty)
                  EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'Could not load messages',
                    message: describeError(state.error!),
                    actionLabel: 'Retry',
                    onAction: () => ref
                        .read(messagesProvider(widget.chatId).notifier)
                        .retry(),
                  )
                else if (state.messages.isEmpty)
                  const EmptyState(
                    icon: Icons.waving_hand_rounded,
                    title: 'Say hello',
                    message: 'Messages you send here will appear instantly.',
                  )
                else
                  ListView.builder(
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount:
                        state.messages.length + (state.loadingMore ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i >= state.messages.length) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                              child: SizedBox(
                                  width: 22,
                                  height: 22,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))),
                        );
                      }
                      final m = state.messages[i];
                      final mine = m.senderId == myId;
                      // Ro'yxat teskari: i+1 — eskiroq, i-1 — yangiroq xabar.
                      final older = i + 1 < state.messages.length
                          ? state.messages[i + 1]
                          : null;
                      final newer = i > 0 ? state.messages[i - 1] : null;
                      final newDay =
                          older == null || !isSameDay(older.createdAt, m.createdAt);
                      final firstInGroup = older == null ||
                          older.senderId != m.senderId ||
                          newDay;
                      final lastInGroup = newer == null ||
                          newer.senderId != m.senderId ||
                          !isSameDay(newer.createdAt, m.createdAt);

                      Widget bubble = MessageBubble(
                        key: ValueKey(m.id),
                        message: m,
                        isMine: mine,
                        status: state.statusOf(m),
                        attachment: state.attachments[m.id],
                        reactions: state.reactions[m.id] ?? const [],
                        myId: myId,
                        showTail: lastInGroup,
                        showName: firstInGroup,
                        senderName: kind == ChatKind.group
                            ? (names[m.senderId]?.title ?? 'Former member')
                            : null,
                        replyTo: m.replyToId == null ? null : byId[m.replyToId],
                        onLongPress: () => _messageActions(m, mine),
                        onReactionTap: (e) => _react(m.id, e),
                      );

                      // Telegram'dagi kabi: chapga surib javob berish.
                      if (!m.isDeleted) {
                        bubble = Dismissible(
                          key: ValueKey('swipe_${m.id}'),
                          direction: DismissDirection.endToStart,
                          dismissThresholds: const {
                            DismissDirection.endToStart: 0.25
                          },
                          confirmDismiss: (_) async {
                            setState(() {
                              _replyTo = m;
                              _editing = null;
                            });
                            _focus.requestFocus();
                            HapticFeedback.selectionClick();
                            return false; // xabar joyida qoladi
                          },
                          background: Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 24),
                              child: Icon(Icons.reply_rounded,
                                  color: theme.colorScheme.primary),
                            ),
                          ),
                          child: bubble,
                        );
                      }

                      return Column(
                        children: [
                          if (newDay) _DayChip(label: formatDayLabel(m.createdAt)),
                          bubble,
                        ],
                      );
                    },
                  ),
                if (_showJump)
                  Positioned(
                    right: 16,
                    bottom: 12,
                    child: FloatingActionButton.small(
                      onPressed: _scrollToLatest,
                      child: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                  ),
              ],
            ),
          ),
          if (_replyTo != null || _editing != null)
            _ComposerBanner(
              icon: _editing != null ? Icons.edit_rounded : Icons.reply_rounded,
              label: _editing != null ? 'Editing message' : 'Replying',
              text: (_editing ?? _replyTo)!.body.isEmpty
                  ? 'Attachment'
                  : (_editing ?? _replyTo)!.body,
              onClose: () => setState(() {
                _replyTo = null;
                if (_editing != null) _input.clear();
                _editing = null;
              }),
            ),
          if (!canPost)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Only admins can send messages in this group.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant)),
              ),
            )
          else
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: _recording
                    ? VoiceRecorderBar(
                        onSend: _sendVoice,
                        onCancel: () {
                          if (mounted) setState(() => _recording = false);
                        },
                        onError: _snack,
                      )
                    : _composer(),
              ),
            ),
          if (_showEmoji && !_recording)
            SizedBox(
              height: 280,
              child: EmojiPicker(
                textEditingController: _input,
                config: const Config(height: 280),
              ),
            ),
        ],
      ),
    );
  }

  Widget _composer() {
    final hasText = _input.text.trim().isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        IconButton(
          tooltip: 'Attach',
          onPressed: (_editing != null || _uploading) ? null : _attach,
          icon: const Icon(Icons.attach_file_rounded),
        ),
        Expanded(
          child: TextField(
            controller: _input,
            focusNode: _focus,
            minLines: 1,
            maxLines: 5,
            maxLength: 4000,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => ref
                .read(messagesProvider(widget.chatId).notifier)
                .notifyTyping(),
            decoration: InputDecoration(
              hintText: 'Message',
              counterText: '',
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              suffixIcon: IconButton(
                tooltip: 'Emoji',
                onPressed: _toggleEmojiPanel,
                icon: Icon(_showEmoji
                    ? Icons.keyboard_rounded
                    : Icons.emoji_emotions_outlined),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        if (hasText || _editing != null)
          IconButton.filled(
            onPressed: (!hasText || _sending) ? null : _submit,
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(_editing != null
                    ? Icons.check_rounded
                    : Icons.send_rounded),
          )
        else
          IconButton.filled(
            tooltip: 'Record voice message',
            onPressed: _uploading ? null : () => setState(() => _recording = true),
            icon: const Icon(Icons.mic_rounded),
          ),
      ],
    );
  }
}

enum ChatKind { unknown, private, group }

class _DayChip extends StatelessWidget {
  const _DayChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant)),
      ),
    );
  }
}

class _ComposerBanner extends StatelessWidget {
  const _ComposerBanner({
    required this.icon,
    required this.label,
    required this.text,
    required this.onClose,
  });

  final IconData icon;
  final String label;
  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12)),
                Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          IconButton(onPressed: onClose, icon: const Icon(Icons.close_rounded)),
        ],
      ),
    );
  }
}
