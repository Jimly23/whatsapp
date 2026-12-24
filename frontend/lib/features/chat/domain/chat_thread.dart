import 'package:cloud_firestore/cloud_firestore.dart';

class ChatThread {
  final String id;
  final List<String> participants;
  final String lastMessage;
  final String lastMessageSenderId;
  final DateTime? lastMessageTime;
  final Map<String, int> unreadCounts;
  final Map<String, DateTime> typingUsers;

  const ChatThread({
    required this.id,
    required this.participants,
    this.lastMessage = '',
    this.lastMessageSenderId = '',
    this.lastMessageTime,
    this.unreadCounts = const {},
    this.typingUsers = const {},
  });

  String otherParticipantId(String currentUserId) {
    return participants.firstWhere(
      (id) => id != currentUserId,
      orElse: () => currentUserId,
    );
  }

  int unreadCountFor(String userId) {
    return unreadCounts[userId] ?? 0;
  }

  bool isUserTyping(
    String userId, {
    Duration timeout = const Duration(seconds: 8),
  }) {
    final ts = typingUsers[userId];
    if (ts == null) return false;
    return DateTime.now().difference(ts) <= timeout;
  }

  factory ChatThread.fromMap(Map<String, dynamic> map, String id) {
    final rawTime = map['lastMessageTime'];
    DateTime? parsedTime;
    if (rawTime is Timestamp) {
      parsedTime = rawTime.toDate();
    } else if (rawTime is DateTime) {
      parsedTime = rawTime;
    }

    final rawUnread = map['unreadCounts'] as Map<String, dynamic>? ?? {};
    final unreadMap = rawUnread.map(
      (key, value) => MapEntry(key, (value as num?)?.toInt() ?? 0),
    );

    final rawTyping = map['typing'] as Map<String, dynamic>? ?? {};
    final typingMap = <String, DateTime>{};
    rawTyping.forEach((key, value) {
      if (value is Timestamp) {
        typingMap[key] = value.toDate();
      } else if (value is DateTime) {
        typingMap[key] = value;
      } else if (value == true) {
        typingMap[key] = DateTime.now();
      }
    });

    return ChatThread(
      id: id,
      participants: List<String>.from(map['participants'] ?? const []),
      lastMessage: (map['lastMessage'] as String?) ?? '',
      lastMessageSenderId: (map['lastMessageSenderId'] as String?) ?? '',
      lastMessageTime: parsedTime,
      unreadCounts: unreadMap,
      typingUsers: typingMap,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'participants': participants,
      'lastMessage': lastMessage,
      'lastMessageSenderId': lastMessageSenderId,
      'lastMessageTime': lastMessageTime != null
          ? Timestamp.fromDate(lastMessageTime!)
          : FieldValue.serverTimestamp(),
      'unreadCounts': unreadCounts,
      'typing': typingUsers.map(
        (key, value) => MapEntry(key, Timestamp.fromDate(value)),
      ),
    };
  }

  ChatThread copyWith({
    String? lastMessage,
    String? lastMessageSenderId,
    DateTime? lastMessageTime,
    Map<String, int>? unreadCounts,
    Map<String, DateTime>? typingUsers,
  }) {
    return ChatThread(
      id: id,
      participants: participants,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageSenderId: lastMessageSenderId ?? this.lastMessageSenderId,
      lastMessageTime: lastMessageTime ?? this.lastMessageTime,
      unreadCounts: unreadCounts ?? this.unreadCounts,
      typingUsers: typingUsers ?? this.typingUsers,
    );
  }
}
