import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:whatsapp_clone/core/network/api_client.dart';
import 'package:whatsapp_clone/core/network/ws_service.dart';
import 'package:whatsapp_clone/features/auth/data/auth_repository.dart';
import 'package:whatsapp_clone/features/auth/domain/app_user.dart';
import 'package:whatsapp_clone/features/chat/data/chat_repository.dart';
import 'package:whatsapp_clone/features/chat/domain/chat_message.dart';
import 'package:whatsapp_clone/features/chat/domain/chat_thread.dart';
import 'package:whatsapp_clone/features/status/data/status_repository.dart';
import 'package:whatsapp_clone/features/status/domain/status_item.dart';

void main() {
  group('Pure Dart JSON domain models', () {
    test('AppUser parses ISO-8601 JSON from Rust backend', () {
      final user = AppUser.fromJson({
        'uid': 'u1',
        'email': 'alice@example.com',
        'displayName': 'Alice',
        'about': 'Online',
        'avatarUrl': null,
        'isOnline': true,
        'lastSeen': '2026-12-24T05:00:00Z',
      });
      expect(user.uid, 'u1');
      expect(user.isOnline, isTrue);
      expect(user.lastSeen, isNotNull);
      expect(user.toJson()['lastSeen'], isA<String>());
    });

    test('ChatThread parses participants, unreadCounts, typing', () {
      final thread = ChatThread.fromJson({
        'id': 'u1_u2',
        'participants': ['u1', 'u2'],
        'lastMessage': 'Halo!',
        'lastMessageSenderId': 'u1',
        'lastMessageTime': '2026-12-24T05:01:00Z',
        'unreadCounts': {'u1': 0, 'u2': 2},
        'typing': {'u2': DateTime.now().toUtc().toIso8601String()},
      });
      expect(thread.otherParticipantId('u1'), 'u2');
      expect(thread.unreadCountFor('u2'), 2);
      expect(thread.isUserTyping('u2'), isTrue);
    });

    test('ChatMessage parses replyTo and imageUrl', () {
      final msg = ChatMessage.fromJson({
        'id': 'm1',
        'chatId': 'u1_u2',
        'senderId': 'u1',
        'text': 'Cek foto',
        'timestamp': '2026-12-24T05:02:00Z',
        'status': 'read',
        'type': 'image',
        'imageUrl': 'http://localhost:8080/uploads/pic.png',
        'replyTo': {
          'messageId': 'm0',
          'senderId': 'u2',
          'senderName': 'Bob',
          'text': 'Kirim fotonya',
          'type': 'text',
        },
        'isForwarded': true,
        'isDeleted': false,
        'deletedFor': ['u3'],
      });
      expect(msg.hasImage, isTrue);
      expect(msg.status, MessageStatus.read);
      expect(msg.replyTo?.senderName, 'Bob');
      expect(msg.deletedFor, ['u3']);
    });

    test('StatusItem parses imageUrl and viewedBy', () {
      final item = StatusItem.fromJson({
        'id': 's1',
        'userId': 'u1',
        'userName': 'Alice',
        'type': 'image',
        'text': 'Pagi!',
        'imageUrl': 'http://localhost:8080/uploads/st.png',
        'backgroundColor': 0xFF000000,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'expiresAt':
            DateTime.now().add(const Duration(hours: 24)).toUtc().toIso8601String(),
        'viewedBy': ['u2'],
      });
      expect(item.isExpired, isFalse);
      expect(item.isViewedBy('u2'), isTrue);
      expect(item.imageUrl, contains('/uploads/st.png'));
    });
  });

  group('Api repositories contract tests', () {
    test('ApiAuthRepository registers, fetches me, and signs out', () async {
      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/auth/register' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'token': 'fake-jwt',
              'user': {
                'uid': 'u1',
                'phoneNumber': '+6281234567890',
                'displayName': 'Alice',
                'about': 'Hi',
                'isOnline': true,
                'lastSeen': '2026-12-24T05:00:00Z',
              },
            }),
            201,
          );
        }
        if (req.url.path == '/api/auth/logout' && req.method == 'POST') {
          expect(req.headers['Authorization'], 'Bearer fake-jwt');
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        return http.Response(jsonEncode({'error': 'not found'}), 404);
      });

      final api = ApiClient(baseUrl: 'http://localhost:8080', httpClient: mockHttp);
      final ws = _NoopWebSocketService();
      final authRepo = ApiAuthRepository(apiClient: api, wsService: ws);

      final user = await authRepo.registerWithPhone(
        phoneNumber: '+6281234567890',
        password: 'password123',
        displayName: 'Alice',
      );
      expect(user.uid, 'u1');
      expect(user.phoneNumber, '+6281234567890');
      expect(api.token, 'fake-jwt');

      await authRepo.signOut();
      expect(api.token, isNull);

      authRepo.dispose();
      ws.dispose();
      api.dispose();
    });

    test('ApiChatRepository sends message and creates private chat', () async {
      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/chats/private' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'id': 'u1_u2',
              'participants': ['u1', 'u2'],
              'lastMessage': '',
              'lastMessageSenderId': '',
              'lastMessageTime': '2026-12-24T05:00:00Z',
              'unreadCounts': {'u1': 0, 'u2': 0},
              'typing': {},
            }),
            200,
          );
        }
        if (req.url.path == '/api/chats/u1_u2/messages' &&
            req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'id': 'm1',
              'chatId': 'u1_u2',
              'senderId': 'u1',
              'text': body['text'],
              'timestamp': '2026-12-24T05:01:00Z',
              'status': 'sent',
              'type': body['type'],
              'isForwarded': false,
              'isDeleted': false,
              'deletedFor': [],
            }),
            201,
          );
        }
        return http.Response('[]', 200);
      });

      final api = ApiClient(baseUrl: 'http://localhost:8080', httpClient: mockHttp);
      final ws = _NoopWebSocketService();
      final chatRepo = ApiChatRepository(apiClient: api, wsService: ws);

      final chatId = await chatRepo.getOrCreatePrivateChat('u1', 'u2');
      expect(chatId, 'u1_u2');

      await chatRepo.sendMessage(
        chatId: chatId,
        senderId: 'u1',
        receiverId: 'u2',
        text: 'Tes API!',
      );
      final messages = await chatRepo.watchMessages(chatId).first;
      expect(messages.length, 1);
      expect(messages.first.text, 'Tes API!');

      chatRepo.dispose();
      ws.dispose();
      api.dispose();
    });

    test('ApiStatusRepository posts text status', () async {
      Map<String, dynamic>? captured;
      final mockHttp = MockClient((req) async {
        if (req.url.path == '/api/statuses' && req.method == 'POST') {
          captured = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'id': 's1',
              'userId': 'u1',
              'userName': 'Alice',
              'type': 'text',
              'text': captured!['text'],
              'backgroundColor': captured!['backgroundColor'],
              'createdAt': '2026-12-24T05:00:00Z',
              'expiresAt': '2026-12-25T05:00:00Z',
              'viewedBy': [],
            }),
            201,
          );
        }
        return http.Response('[]', 200);
      });

      final api = ApiClient(baseUrl: 'http://localhost:8080', httpClient: mockHttp);
      final ws = WebSocketService(baseUrl: 'http://localhost:8080');
      final statusRepo = ApiStatusRepository(apiClient: api, wsService: ws);

      await statusRepo.createTextStatus(
        user: const AppUser(
          uid: 'u1',
          phoneNumber: '+6281234567890',
          displayName: 'Alice',
        ),
        text: 'Status halo',
        backgroundColor: 0xFF075E54,
      );
      expect(captured?['text'], 'Status halo');
      expect(captured?['type'], 'text');

      statusRepo.dispose();
      ws.dispose();
      api.dispose();
    });
  });
}

class _NoopWebSocketService extends WebSocketService {
  _NoopWebSocketService() : super(baseUrl: 'http://localhost:8080');

  @override
  void connect(String token) {}

  @override
  void sendTyping(String chatId, bool isTyping) {}

  @override
  void sendHeartbeat() {}

  @override
  void disconnect() {}
}
