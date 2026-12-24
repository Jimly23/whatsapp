import 'dart:async';
import 'dart:convert';
import '../../../core/network/api_client.dart';
import '../../../core/network/ws_service.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/app_user.dart';
import '../domain/chat_message.dart';
import '../domain/chat_thread.dart';

abstract class ChatRepository {
  Stream<List<ChatThread>> watchUserChats(String currentUserId);
  Stream<ChatThread?> watchChat(String chatId);
  Stream<List<ChatMessage>> watchMessages(String chatId);
  Stream<List<AppUser>> watchAllUsers(String currentUserId);
  Stream<AppUser?> watchUser(String userId);
  Future<String> getOrCreatePrivateChat(
    String currentUserId,
    String otherUserId,
  );
  Future<void> sendMessage({
    required String chatId,
    required String senderId,
    required String receiverId,
    required String text,
    MessageType type = MessageType.text,
    String? imageBase64,
    String? imageUrl,
    ReplyToMessage? replyTo,
    bool isForwarded = false,
  });
  Future<void> setTyping(String chatId, String userId, bool isTyping);
  Future<void> deleteMessageForEveryone({
    required String chatId,
    required String messageId,
  });
  Future<void> deleteMessageForMe({
    required String chatId,
    required String messageId,
    required String currentUserId,
  });
  Future<void> markChatAsRead(String chatId, String currentUserId);
}

/// ChatRepository backed by the Rust REST + WebSocket API.
class ApiChatRepository implements ChatRepository {
  final ApiClient _api;
  final WebSocketService _ws;

  final _chatsController = StreamController<List<ChatThread>>.broadcast();
  final _messagesController = StreamController<String>.broadcast();
  final _usersController = StreamController<List<AppUser>>.broadcast();
  final _userUpdateController = StreamController<String>.broadcast();

  final Map<String, ChatThread> _chatsById = {};
  final Map<String, List<ChatMessage>> _messagesByChat = {};
  final Map<String, AppUser> _usersById = {};

  StreamSubscription<Map<String, dynamic>>? _wsSubscription;

  ApiChatRepository({
    required ApiClient apiClient,
    required WebSocketService wsService,
  })  : _api = apiClient,
        _ws = wsService {
    _wsSubscription = _ws.events.listen(_handleWsEvent);
  }

  void _handleWsEvent(Map<String, dynamic> payload) {
    final event = payload['event'] as String?;
    switch (event) {
      case 'message:new':
        final chatId = payload['chatId'] as String?;
        final rawMsg = payload['message'];
        if (chatId != null && rawMsg is Map<String, dynamic>) {
          final msg = ChatMessage.fromJson(rawMsg);
          final list = _messagesByChat.putIfAbsent(chatId, () => []);
          final existingIndex = list.indexWhere((m) => m.id == msg.id);
          if (existingIndex == -1) {
            list.insert(0, msg);
          } else {
            list[existingIndex] = msg;
          }
          _messagesController.add(chatId);
        }
        break;

      case 'message:deleted':
        final chatId = payload['chatId'] as String?;
        final messageId = payload['messageId'] as String?;
        final scope = payload['scope'] as String?;
        final userId = payload['userId'] as String?;
        if (chatId == null || messageId == null) return;
        final list = _messagesByChat[chatId];
        if (list == null) return;
        final idx = list.indexWhere((m) => m.id == messageId);
        if (idx == -1) return;
        if (scope == 'everyone') {
          list[idx] = list[idx].copyWith(
            isDeleted: true,
            text: '',
            type: MessageType.text,
            clearImageBase64: true,
            clearImageUrl: true,
            clearReplyTo: true,
          );
        } else if (scope == 'me' && userId != null) {
          final existing = list[idx];
          if (!existing.deletedFor.contains(userId)) {
            list[idx] = existing.copyWith(
              deletedFor: [...existing.deletedFor, userId],
            );
          }
        }
        _messagesController.add(chatId);
        break;

      case 'message:read':
        final chatId = payload['chatId'] as String?;
        final readerId = payload['readerId'] as String?;
        if (chatId == null || readerId == null) return;
        final list = _messagesByChat[chatId];
        if (list != null) {
          bool changed = false;
          for (var i = 0; i < list.length; i++) {
            if (list[i].senderId != readerId &&
                list[i].status != MessageStatus.read) {
              list[i] = list[i].copyWith(status: MessageStatus.read);
              changed = true;
            }
          }
          if (changed) _messagesController.add(chatId);
        }
        break;

      case 'chat:updated':
        final rawChat = payload['chat'];
        if (rawChat is Map<String, dynamic>) {
          final chat = ChatThread.fromJson(rawChat);
          _chatsById[chat.id] = chat;
          _chatsController.add(_sortedChats());
        }
        break;

      case 'typing:update':
        final chatId = payload['chatId'] as String?;
        final userId = payload['userId'] as String?;
        final isTyping = payload['isTyping'] == true;
        if (chatId == null || userId == null) return;
        final existing = _chatsById[chatId];
        if (existing != null) {
          final updatedTyping = Map<String, DateTime>.from(existing.typingUsers);
          if (isTyping) {
            updatedTyping[userId] = DateTime.now();
          } else {
            updatedTyping.remove(userId);
          }
          _chatsById[chatId] = existing.copyWith(typingUsers: updatedTyping);
          _chatsController.add(_sortedChats());
        }
        break;

      case 'user:presence':
        final userId = payload['userId'] as String?;
        final isOnline = payload['isOnline'] == true;
        final rawLastSeen = payload['lastSeen'] as String?;
        if (userId == null) return;
        final existing = _usersById[userId];
        if (existing != null) {
          _usersById[userId] = existing.copyWith(
            isOnline: isOnline,
            lastSeen: rawLastSeen != null
                ? DateTime.tryParse(rawLastSeen)?.toLocal()
                : DateTime.now(),
          );
          _usersController.add(_usersById.values.toList());
          _userUpdateController.add(userId);
        }
        break;
    }
  }

  List<ChatThread> _sortedChats([String? currentUserId]) {
    final list = _chatsById.values
        .where((c) =>
            currentUserId == null || c.participants.contains(currentUserId))
        .toList()
      ..sort(
        (a, b) => (b.lastMessageTime ?? DateTime(2000))
            .compareTo(a.lastMessageTime ?? DateTime(2000)),
      );
    return list;
  }

  Future<void> _fetchChats() async {
    final data = await _api.get('/api/chats') as List<dynamic>;
    _chatsById.clear();
    for (final item in data) {
      if (item is Map<String, dynamic>) {
        final chat = ChatThread.fromJson(item);
        _chatsById[chat.id] = chat;
      }
    }
    _chatsController.add(_sortedChats());
  }

  Future<void> _fetchChat(String chatId) async {
    final data = await _api.get('/api/chats/$chatId') as Map<String, dynamic>;
    final chat = ChatThread.fromJson(data);
    _chatsById[chat.id] = chat;
    _chatsController.add(_sortedChats());
  }

  Future<void> _fetchMessages(String chatId) async {
    final data =
        await _api.get('/api/chats/$chatId/messages') as List<dynamic>;
    final parsed = data
        .whereType<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .toList();
    _messagesByChat[chatId] = parsed;
    _messagesController.add(chatId);
  }

  Future<void> _fetchUsers() async {
    final data = await _api.get('/api/users') as List<dynamic>;
    for (final item in data) {
      if (item is Map<String, dynamic>) {
        final user = AppUser.fromJson(item);
        _usersById[user.uid] = user;
      }
    }
    _usersController.add(_usersById.values.toList());
  }

  Future<AppUser?> _fetchUser(String userId) async {
    try {
      final data = await _api.get('/api/users/$userId') as Map<String, dynamic>;
      final user = AppUser.fromJson(data);
      _usersById[user.uid] = user;
      _userUpdateController.add(user.uid);
      return user;
    } catch (_) {
      return _usersById[userId];
    }
  }

  @override
  Stream<List<ChatThread>> watchUserChats(String currentUserId) async* {
    if (_chatsById.isNotEmpty) {
      yield _sortedChats(currentUserId);
    }
    try {
      await _fetchChats();
    } catch (_) {
      // Emit whatever is cached if fetch temporarily fails
    }
    yield _sortedChats(currentUserId);
    yield* _chatsController.stream.map((_) => _sortedChats(currentUserId));
  }

  @override
  Stream<ChatThread?> watchChat(String chatId) async* {
    if (_chatsById.containsKey(chatId)) {
      yield _chatsById[chatId];
    }
    try {
      await _fetchChat(chatId);
    } catch (_) {
      // Ignore transient errors
    }
    yield _chatsById[chatId];
    yield* _chatsController.stream.map((_) => _chatsById[chatId]);
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String chatId) async* {
    if (_messagesByChat.containsKey(chatId)) {
      yield List.unmodifiable(_messagesByChat[chatId]!);
    }
    try {
      await _fetchMessages(chatId);
    } catch (_) {
      // Keep cached messages on transient error
    }
    yield List.unmodifiable(_messagesByChat[chatId] ?? const []);
    yield* _messagesController.stream
        .where((id) => id == chatId)
        .map((_) => List.unmodifiable(_messagesByChat[chatId] ?? const []));
  }

  @override
  Stream<List<AppUser>> watchAllUsers(String currentUserId) async* {
    try {
      await _fetchUsers();
    } catch (_) {
      // Ignore transient errors
    }
    yield _usersById.values.where((u) => u.uid != currentUserId).toList();
    yield* _usersController.stream.map(
      (users) => users.where((u) => u.uid != currentUserId).toList(),
    );
  }

  @override
  Stream<AppUser?> watchUser(String userId) async* {
    if (_usersById.containsKey(userId)) {
      yield _usersById[userId];
    }
    final fetched = await _fetchUser(userId);
    yield fetched;
    yield* _userUpdateController.stream
        .where((id) => id == userId)
        .map((_) => _usersById[userId]);
  }

  @override
  Future<String> getOrCreatePrivateChat(
    String currentUserId,
    String otherUserId,
  ) async {
    final data = await _api.post(
      '/api/chats/private',
      body: {'otherUserId': otherUserId},
    ) as Map<String, dynamic>;
    final chat = ChatThread.fromJson(data);
    _chatsById[chat.id] = chat;
    _chatsController.add(_sortedChats());
    return chat.id;
  }

  @override
  Future<void> sendMessage({
    required String chatId,
    required String senderId,
    required String receiverId,
    required String text,
    MessageType type = MessageType.text,
    String? imageBase64,
    String? imageUrl,
    ReplyToMessage? replyTo,
    bool isForwarded = false,
  }) async {
    final trimmed = text.trim();
    String? resolvedImageUrl = imageUrl;

    if (type == MessageType.image &&
        (resolvedImageUrl == null || resolvedImageUrl.isEmpty) &&
        imageBase64 != null &&
        imageBase64.isNotEmpty) {
      final bytes = base64Decode(imageBase64);
      resolvedImageUrl = await _api.uploadImage(
        bytes,
        filename: 'chat_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
    }

    final hasImage = type == MessageType.image &&
        resolvedImageUrl != null &&
        resolvedImageUrl.isNotEmpty;
    if (trimmed.isEmpty && !hasImage) return;

    final data = await _api.post(
      '/api/chats/$chatId/messages',
      body: {
        'text': trimmed,
        'type': type.name,
        'imageUrl': ?resolvedImageUrl,
        if (replyTo != null) 'replyTo': replyTo.toMap(),
        'isForwarded': isForwarded,
      },
    ) as Map<String, dynamic>;

    final msg = ChatMessage.fromJson(data);
    final list = _messagesByChat.putIfAbsent(chatId, () => []);
    if (!list.any((m) => m.id == msg.id)) {
      list.insert(0, msg);
      _messagesController.add(chatId);
    }
  }

  @override
  Future<void> setTyping(String chatId, String userId, bool isTyping) async {
    _ws.sendTyping(chatId, isTyping);
  }

  @override
  Future<void> deleteMessageForEveryone({
    required String chatId,
    required String messageId,
  }) async {
    await _api.delete(
      '/api/chats/$chatId/messages/$messageId',
      query: {'scope': 'everyone'},
    );
  }

  @override
  Future<void> deleteMessageForMe({
    required String chatId,
    required String messageId,
    required String currentUserId,
  }) async {
    await _api.delete(
      '/api/chats/$chatId/messages/$messageId',
      query: {'scope': 'me'},
    );
  }

  @override
  Future<void> markChatAsRead(String chatId, String currentUserId) async {
    await _api.post('/api/chats/$chatId/read');
  }

  void dispose() {
    _wsSubscription?.cancel();
    _chatsController.close();
    _messagesController.close();
    _usersController.close();
    _userUpdateController.close();
  }
}

/// In-memory demo chat repository used when API_BASE_URL is not configured.
class MockChatRepository implements ChatRepository {
  final _chatsController = StreamController<List<ChatThread>>.broadcast();
  final _messagesController = StreamController<String>.broadcast();
  final Set<Timer> _timers = {};

  final List<ChatThread> _chats = [
    ChatThread(
      id: 'demo_me_user_budi',
      participants: const ['demo_me', 'user_budi'],
      lastMessage: 'Halo! Proyek Flutter-nya sudah jalan?',
      lastMessageSenderId: 'user_budi',
      lastMessageTime: DateTime.now().subtract(const Duration(minutes: 4)),
      unreadCounts: const {'demo_me': 1, 'user_budi': 0},
    ),
    ChatThread(
      id: 'demo_me_user_siti',
      participants: const ['demo_me', 'user_siti'],
      lastMessage: 'Oke, nanti kita review desain UI-nya ya.',
      lastMessageSenderId: 'demo_me',
      lastMessageTime: DateTime.now().subtract(const Duration(hours: 2)),
      unreadCounts: const {'demo_me': 0, 'user_siti': 0},
    ),
  ];

  final Map<String, List<ChatMessage>> _messagesByChat = {
    'demo_me_user_budi': [
      ChatMessage(
        id: 'm2',
        chatId: 'demo_me_user_budi',
        senderId: 'user_budi',
        text: 'Halo! Proyek Flutter-nya sudah jalan?',
        timestamp: DateTime.now().subtract(const Duration(minutes: 4)),
        status: MessageStatus.delivered,
      ),
      ChatMessage(
        id: 'm1',
        chatId: 'demo_me_user_budi',
        senderId: 'demo_me',
        text: 'Hai Budi, baru mulai setup arsitektur MVP nih.',
        timestamp: DateTime.now().subtract(const Duration(minutes: 10)),
        status: MessageStatus.read,
      ),
    ],
    'demo_me_user_siti': [
      ChatMessage(
        id: 'm3',
        chatId: 'demo_me_user_siti',
        senderId: 'user_siti',
        text: 'Mantap, pakai backend Rust & SQLite kan?',
        timestamp: DateTime.now().subtract(const Duration(hours: 2, minutes: 5)),
        status: MessageStatus.read,
      ),
      ChatMessage(
        id: 'm4',
        chatId: 'demo_me_user_siti',
        senderId: 'demo_me',
        text: 'Oke, nanti kita review desain UI-nya ya.',
        timestamp: DateTime.now().subtract(const Duration(hours: 2)),
        status: MessageStatus.read,
      ),
    ],
  };

  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }

  void _schedule(Duration delay, void Function() callback) {
    late Timer timer;
    timer = Timer(delay, () {
      _timers.remove(timer);
      callback();
    });
    _timers.add(timer);
  }

  @override
  Stream<List<ChatThread>> watchUserChats(String currentUserId) async* {
    yield _sortedChats(currentUserId);
    yield* _chatsController.stream.map((_) => _sortedChats(currentUserId));
  }

  @override
  Stream<ChatThread?> watchChat(String chatId) async* {
    yield _findChat(chatId);
    yield* _chatsController.stream.map((_) => _findChat(chatId));
  }

  ChatThread? _findChat(String chatId) {
    final index = _chats.indexWhere((c) => c.id == chatId);
    if (index == -1) return null;
    return _chats[index];
  }

  List<ChatThread> _sortedChats(String currentUserId) {
    final list = _chats
        .where((c) => c.participants.contains(currentUserId))
        .toList()
      ..sort(
        (a, b) => (b.lastMessageTime ?? DateTime(2000))
            .compareTo(a.lastMessageTime ?? DateTime(2000)),
      );
    return list;
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String chatId) async* {
    yield List.unmodifiable(_messagesByChat[chatId] ?? const []);
    yield* _messagesController.stream
        .where((id) => id == chatId)
        .map((_) => List.unmodifiable(_messagesByChat[chatId] ?? const []));
  }

  @override
  Stream<List<AppUser>> watchAllUsers(String currentUserId) async* {
    yield MockAuthRepository.demoUsers
        .where((u) => u.uid != currentUserId)
        .toList();
  }

  @override
  Stream<AppUser?> watchUser(String userId) async* {
    final user = MockAuthRepository.demoUsers.cast<AppUser?>().firstWhere(
          (u) => u?.uid == userId,
          orElse: () => null,
        );
    yield user;
  }

  @override
  Future<String> getOrCreatePrivateChat(
    String currentUserId,
    String otherUserId,
  ) async {
    final sorted = [currentUserId, otherUserId]..sort();
    final chatId = '${sorted[0]}_${sorted[1]}';
    final exists = _chats.any((c) => c.id == chatId);
    if (!exists) {
      _chats.add(ChatThread(
        id: chatId,
        participants: [currentUserId, otherUserId],
        lastMessageTime: DateTime.now(),
        unreadCounts: {currentUserId: 0, otherUserId: 0},
      ));
      _messagesByChat[chatId] = [];
      _chatsController.add(_chats);
    }
    return chatId;
  }

  @override
  Future<void> sendMessage({
    required String chatId,
    required String senderId,
    required String receiverId,
    required String text,
    MessageType type = MessageType.text,
    String? imageBase64,
    String? imageUrl,
    ReplyToMessage? replyTo,
    bool isForwarded = false,
  }) async {
    final trimmed = text.trim();
    final hasImage = type == MessageType.image &&
        ((imageBase64 != null && imageBase64.isNotEmpty) ||
            (imageUrl != null && imageUrl.isNotEmpty));
    if (trimmed.isEmpty && !hasImage) return;

    final msg = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      chatId: chatId,
      senderId: senderId,
      text: trimmed,
      timestamp: DateTime.now(),
      status: MessageStatus.sent,
      type: type,
      imageBase64: imageBase64,
      imageUrl: imageUrl,
      replyTo: replyTo,
      isForwarded: isForwarded,
    );

    final list = _messagesByChat.putIfAbsent(chatId, () => []);
    list.insert(0, msg);

    final lastMsgPreview = type == MessageType.image
        ? (trimmed.isNotEmpty ? '📷 $trimmed' : '📷 Foto')
        : trimmed;

    final index = _chats.indexWhere((c) => c.id == chatId);
    if (index != -1) {
      final old = _chats[index];
      final updatedTyping = Map<String, DateTime>.from(old.typingUsers)
        ..remove(senderId);
      _chats[index] = old.copyWith(
        lastMessage: lastMsgPreview,
        lastMessageSenderId: senderId,
        lastMessageTime: msg.timestamp,
        unreadCounts: {
          ...old.unreadCounts,
          receiverId: (old.unreadCounts[receiverId] ?? 0) + 1,
        },
        typingUsers: updatedTyping,
      );
    }

    _messagesController.add(chatId);
    _chatsController.add(_chats);

    // In Demo Mode, simulate the other participant briefly typing and replying
    if (senderId == 'demo_me' && !isForwarded) {
      _schedule(const Duration(milliseconds: 400), () {
        setTyping(chatId, receiverId, true);
      });
      _schedule(const Duration(milliseconds: 1600), () {
        setTyping(chatId, receiverId, false);
        _appendDemoReply(chatId, receiverId, senderId, msg);
      });
    }
  }

  void _appendDemoReply(
    String chatId,
    String botUserId,
    String meId,
    ChatMessage original,
  ) {
    final replyText = original.type == MessageType.image
        ? 'Wah, fotonya keren! 👍'
        : 'Siap, pesan "${original.text}" sudah diterima!';

    final replyMsg = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      chatId: chatId,
      senderId: botUserId,
      text: replyText,
      timestamp: DateTime.now(),
      status: MessageStatus.delivered,
    );

    final list = _messagesByChat.putIfAbsent(chatId, () => []);
    list.insert(0, replyMsg);

    final index = _chats.indexWhere((c) => c.id == chatId);
    if (index != -1) {
      final old = _chats[index];
      _chats[index] = old.copyWith(
        lastMessage: replyText,
        lastMessageSenderId: botUserId,
        lastMessageTime: replyMsg.timestamp,
      );
    }

    _messagesController.add(chatId);
    _chatsController.add(_chats);
  }

  @override
  Future<void> setTyping(String chatId, String userId, bool isTyping) async {
    final index = _chats.indexWhere((c) => c.id == chatId);
    if (index == -1) return;
    final old = _chats[index];
    final updatedTyping = Map<String, DateTime>.from(old.typingUsers);
    if (isTyping) {
      updatedTyping[userId] = DateTime.now();
    } else {
      updatedTyping.remove(userId);
    }
    _chats[index] = old.copyWith(typingUsers: updatedTyping);
    _chatsController.add(_chats);
  }

  @override
  Future<void> deleteMessageForEveryone({
    required String chatId,
    required String messageId,
  }) async {
    final list = _messagesByChat[chatId];
    if (list == null) return;
    final msgIndex = list.indexWhere((m) => m.id == messageId);
    if (msgIndex == -1) return;

    list[msgIndex] = list[msgIndex].copyWith(
      isDeleted: true,
      text: '',
      type: MessageType.text,
      clearImageBase64: true,
      clearImageUrl: true,
      clearReplyTo: true,
    );

    if (msgIndex == 0) {
      final chatIndex = _chats.indexWhere((c) => c.id == chatId);
      if (chatIndex != -1) {
        _chats[chatIndex] = _chats[chatIndex].copyWith(
          lastMessage: 'Pesan ini telah dihapus',
        );
        _chatsController.add(_chats);
      }
    }

    _messagesController.add(chatId);
  }

  @override
  Future<void> deleteMessageForMe({
    required String chatId,
    required String messageId,
    required String currentUserId,
  }) async {
    final list = _messagesByChat[chatId];
    if (list == null) return;
    final msgIndex = list.indexWhere((m) => m.id == messageId);
    if (msgIndex == -1) return;

    final existing = list[msgIndex];
    if (!existing.deletedFor.contains(currentUserId)) {
      list[msgIndex] = existing.copyWith(
        deletedFor: [...existing.deletedFor, currentUserId],
      );
      _messagesController.add(chatId);
    }
  }

  @override
  Future<void> markChatAsRead(String chatId, String currentUserId) async {
    final index = _chats.indexWhere((c) => c.id == chatId);
    if (index != -1) {
      final old = _chats[index];
      _chats[index] = old.copyWith(
        unreadCounts: {
          ...old.unreadCounts,
          currentUserId: 0,
        },
      );
      _chatsController.add(_chats);
    }

    final list = _messagesByChat[chatId];
    if (list != null) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].senderId != currentUserId &&
            list[i].status != MessageStatus.read) {
          list[i] = list[i].copyWith(status: MessageStatus.read);
        }
      }
      _messagesController.add(chatId);
    }
  }
}
