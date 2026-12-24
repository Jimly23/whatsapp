import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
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
  Future<String> getOrCreatePrivateChat(String currentUserId, String otherUserId);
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

class FirestoreChatRepository implements ChatRepository {
  final FirebaseFirestore _firestore;

  FirestoreChatRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  String _privateChatId(String uidA, String uidB) {
    final sorted = [uidA, uidB]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }

  @override
  Stream<List<ChatThread>> watchUserChats(String currentUserId) {
    return _firestore
        .collection('chats')
        .where('participants', arrayContains: currentUserId)
        .orderBy('lastMessageTime', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => ChatThread.fromMap(doc.data(), doc.id))
            .toList());
  }

  @override
  Stream<ChatThread?> watchChat(String chatId) {
    return _firestore.collection('chats').doc(chatId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return ChatThread.fromMap(doc.data()!, doc.id);
    });
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String chatId) {
    return _firestore
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => ChatMessage.fromMap(doc.data(), doc.id))
            .toList());
  }

  @override
  Stream<List<AppUser>> watchAllUsers(String currentUserId) {
    return _firestore.collection('users').snapshots().map((snap) => snap.docs
        .where((doc) => doc.id != currentUserId)
        .map((doc) => AppUser.fromMap(doc.data(), doc.id))
        .toList());
  }

  @override
  Stream<AppUser?> watchUser(String userId) {
    return _firestore.collection('users').doc(userId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return AppUser.fromMap(doc.data()!, doc.id);
    });
  }

  @override
  Future<String> getOrCreatePrivateChat(
    String currentUserId,
    String otherUserId,
  ) async {
    final chatId = _privateChatId(currentUserId, otherUserId);
    final docRef = _firestore.collection('chats').doc(chatId);
    final doc = await docRef.get();
    if (!doc.exists) {
      await docRef.set({
        'participants': [currentUserId, otherUserId],
        'lastMessage': '',
        'lastMessageSenderId': '',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'unreadCounts': {
          currentUserId: 0,
          otherUserId: 0,
        },
        'typing': <String, dynamic>{},
      });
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

    final chatRef = _firestore.collection('chats').doc(chatId);
    final messageRef = chatRef.collection('messages').doc();

    final lastMsgPreview = type == MessageType.image
        ? (trimmed.isNotEmpty ? '📷 $trimmed' : '📷 Foto')
        : trimmed;

    final batch = _firestore.batch();
    batch.set(messageRef, {
      'chatId': chatId,
      'senderId': senderId,
      'text': trimmed,
      'timestamp': FieldValue.serverTimestamp(),
      'status': MessageStatus.sent.name,
      'type': type.name,
      if (imageBase64 != null) 'imageBase64': imageBase64,
      if (imageUrl != null) 'imageUrl': imageUrl,
      if (replyTo != null) 'replyTo': replyTo.toMap(),
      'isForwarded': isForwarded,
      'isDeleted': false,
      'deletedFor': <String>[],
    });

    batch.set(
      chatRef,
      {
        'lastMessage': lastMsgPreview,
        'lastMessageSenderId': senderId,
        'lastMessageTime': FieldValue.serverTimestamp(),
        'unreadCounts.$receiverId': FieldValue.increment(1),
        'typing.$senderId': FieldValue.delete(),
      },
      SetOptions(merge: true),
    );

    await batch.commit();
  }

  @override
  Future<void> setTyping(String chatId, String userId, bool isTyping) async {
    final chatRef = _firestore.collection('chats').doc(chatId);
    await chatRef.update({
      'typing.$userId':
          isTyping ? FieldValue.serverTimestamp() : FieldValue.delete(),
    });
  }

  @override
  Future<void> deleteMessageForEveryone({
    required String chatId,
    required String messageId,
  }) async {
    final chatRef = _firestore.collection('chats').doc(chatId);
    final msgRef = chatRef.collection('messages').doc(messageId);

    final latestSnap = await chatRef
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .limit(1)
        .get();

    final batch = _firestore.batch();
    batch.update(msgRef, {
      'isDeleted': true,
      'text': '',
      'type': MessageType.text.name,
      'imageBase64': FieldValue.delete(),
      'imageUrl': FieldValue.delete(),
      'replyTo': FieldValue.delete(),
    });

    if (latestSnap.docs.isNotEmpty && latestSnap.docs.first.id == messageId) {
      batch.set(
        chatRef,
        {'lastMessage': 'Pesan ini telah dihapus'},
        SetOptions(merge: true),
      );
    }

    await batch.commit();
  }

  @override
  Future<void> deleteMessageForMe({
    required String chatId,
    required String messageId,
    required String currentUserId,
  }) async {
    final msgRef = _firestore
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .doc(messageId);
    await msgRef.update({
      'deletedFor': FieldValue.arrayUnion([currentUserId]),
    });
  }

  @override
  Future<void> markChatAsRead(String chatId, String currentUserId) async {
    final chatRef = _firestore.collection('chats').doc(chatId);
    await chatRef.set({
      'unreadCounts.$currentUserId': 0,
    }, SetOptions(merge: true));

    final unreadMessages = await chatRef
        .collection('messages')
        .where('status', isNotEqualTo: MessageStatus.read.name)
        .get();

    final toUpdate = unreadMessages.docs
        .where((doc) => doc.data()['senderId'] != currentUserId)
        .toList();

    if (toUpdate.isEmpty) return;
    final batch = _firestore.batch();
    for (final doc in toUpdate) {
      batch.update(doc.reference, {'status': MessageStatus.read.name});
    }
    await batch.commit();
  }
}

/// In-memory demo chat repository used when Firebase is not yet configured.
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
        text: 'Mantap, pakai Firebase Auth & Firestore kan?',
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
      ..sort((a, b) => (b.lastMessageTime ?? DateTime(2000))
          .compareTo(a.lastMessageTime ?? DateTime(2000)));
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
