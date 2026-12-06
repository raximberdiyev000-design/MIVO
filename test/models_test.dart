import 'package:flutter_test/flutter_test.dart';
import 'package:mivo_messenger/core/models/chat_summary.dart';
import 'package:mivo_messenger/core/models/extras.dart';
import 'package:mivo_messenger/core/models/message.dart';
import 'package:mivo_messenger/core/models/profile.dart';
import 'package:mivo_messenger/features/messages/messages_notifier.dart';

Map<String, dynamic> _msg({
  String id = 'm1',
  String sender = 'u1',
  String kind = 'text',
  String? body = 'hi',
  String created = '2026-01-01T10:00:00Z',
  String? delivered,
  String? deleted,
}) =>
    {
      'id': id,
      'conversation_id': 'c1',
      'sender_id': sender,
      'kind': kind,
      'body': body,
      'created_at': created,
      'delivered_at': delivered,
      'deleted_at': deleted,
    };

void main() {
  group('Message', () {
    test('parses fields and deleted flag', () {
      final m = Message.fromMap(_msg(deleted: '2026-01-01T11:00:00Z', body: ''));
      expect(m.isDeleted, isTrue);
      expect(m.body, '');
      expect(m.kind, 'text');
    });
  });

  group('MessagesState.statusOf', () {
    final m = Message.fromMap(_msg(created: '2026-01-01T10:00:00Z'));

    test('sent when not delivered or read', () {
      expect(const MessagesState().statusOf(m), DeliveryStatus.sent);
    });

    test('delivered when deliveredAt is set', () {
      final d = Message.fromMap(_msg(delivered: '2026-01-01T10:00:05Z'));
      expect(const MessagesState().statusOf(d), DeliveryStatus.delivered);
    });

    test('read when the other member read after it was sent', () {
      final s = MessagesState(otherReadAt: DateTime.utc(2026, 1, 1, 10, 5));
      expect(s.statusOf(m), DeliveryStatus.read);
    });

    test('not read when the other member read before it was sent', () {
      final s = MessagesState(otherReadAt: DateTime.utc(2026, 1, 1, 9, 0));
      expect(s.statusOf(m), isNot(DeliveryStatus.read));
    });
  });

  group('ChatSummary', () {
    Map<String, dynamic> row({String type = 'private', String? kind = 'text'}) => {
          'conversation_id': 'c1',
          'type': type,
          'title': 'Team',
          'other_user_id': 'u2',
          'other_username': 'ali',
          'other_display_name': 'Ali',
          'last_message_id': kind == null ? null : 'm1',
          'last_message_body': 'hello\nworld',
          'last_message_kind': kind,
          'last_message_sender': 'me',
          'last_message_at': '2026-01-01T10:00:00Z',
          'unread': 3,
        };

    test('private chat uses the other user as title', () {
      final c = ChatSummary.fromMap(row());
      expect(c.title, 'Ali');
      expect(c.unread, 3);
      expect(c.avatarBucket, 'avatars');
    });

    test('group chat uses group title and media bucket', () {
      final c = ChatSummary.fromMap(row(type: 'group'));
      expect(c.title, 'Team');
      expect(c.avatarBucket, 'chat-media');
    });

    test('preview prefixes own messages and flattens newlines', () {
      final c = ChatSummary.fromMap(row());
      expect(c.preview('me'), 'You: hello world');
      expect(c.preview('other'), 'hello world');
    });

    test('preview for empty chat and media kinds', () {
      expect(ChatSummary.fromMap(row(kind: null)).preview('me'), 'No messages yet');
      expect(ChatSummary.fromMap(row(kind: 'voice')).preview('other'), 'Voice message');
    });
  });

  group('Profile / UserSettings / GroupDetails', () {
    test('profile completeness', () {
      expect(const Profile(id: '1').isComplete, isFalse);
      expect(const Profile(id: '1', username: 'ali', displayName: 'Ali').isComplete,
          isTrue);
    });

    test('settings defaults and copyWith', () {
      const s = UserSettings();
      expect(s.showOnline, isTrue);
      expect(s.copyWith(showOnline: false).showOnline, isFalse);
      expect(s.copyWith(pushPreview: false).showOnline, isTrue);
    });

    test('group posting permission', () {
      GroupDetails g(String role, bool onlyAdmins) => GroupDetails(
            id: 'g',
            title: 't',
            description: '',
            avatarPath: null,
            onlyAdminsPost: onlyAdmins,
            members: const [],
            myRole: role,
          );
      expect(g('member', false).canPost, isTrue);
      expect(g('member', true).canPost, isFalse);
      expect(g('admin', true).canPost, isTrue);
      expect(g('owner', true).iAmOwner, isTrue);
    });
  });
}
