import 'package:cloud_firestore/cloud_firestore.dart';

class ChatThread {
  final String id;
  final List<String> participants;
  final String lastMessage;
  final String lastMessageSenderId;
  final DateTime? lastMessageTime;
  final Map<String, int> unreadCounts;

  const ChatThread({
    required this.id,
    required this.participants,
    this.lastMessage = '',
    this.lastMessageSenderId = '',
    this.lastMessageTime,
    this.unreadCounts = const {},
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

    return ChatThread(
      id: id,
      participants: List<String>.from(map['participants'] ?? const []),
      lastMessage: (map['lastMessage'] as String?) ?? '',
      lastMessageSenderId: (map['lastMessageSenderId'] as String?) ?? '',
      lastMessageTime: parsedTime,
      unreadCounts: unreadMap,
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
    };
  }
}
