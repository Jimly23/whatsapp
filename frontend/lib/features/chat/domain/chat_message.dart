enum MessageStatus {
  sending,
  sent,
  delivered,
  read;

  static MessageStatus fromString(String? value) {
    return MessageStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MessageStatus.sent,
    );
  }
}

enum MessageType {
  text,
  image;

  static MessageType fromString(String? value) {
    return MessageType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MessageType.text,
    );
  }
}

class ReplyToMessage {
  final String messageId;
  final String senderId;
  final String senderName;
  final String text;
  final MessageType type;

  const ReplyToMessage({
    required this.messageId,
    required this.senderId,
    required this.senderName,
    required this.text,
    this.type = MessageType.text,
  });

  factory ReplyToMessage.fromMap(Map<String, dynamic> map) {
    return ReplyToMessage(
      messageId: (map['messageId'] as String?) ?? '',
      senderId: (map['senderId'] as String?) ?? '',
      senderName: (map['senderName'] as String?) ?? '',
      text: (map['text'] as String?) ?? '',
      type: MessageType.fromString(map['type'] as String?),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'messageId': messageId,
      'senderId': senderId,
      'senderName': senderName,
      'text': text,
      'type': type.name,
    };
  }

  String get previewLabel {
    if (type == MessageType.image) {
      return text.isNotEmpty ? '📷 $text' : '📷 Foto';
    }
    return text;
  }
}

class ChatMessage {
  final String id;
  final String chatId;
  final String senderId;
  final String text;
  final DateTime timestamp;
  final MessageStatus status;
  final MessageType type;
  final String? imageBase64;
  final String? imageUrl;
  final ReplyToMessage? replyTo;
  final bool isForwarded;
  final bool isDeleted;
  final List<String> deletedFor;

  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.text,
    required this.timestamp,
    this.status = MessageStatus.sent,
    this.type = MessageType.text,
    this.imageBase64,
    this.imageUrl,
    this.replyTo,
    this.isForwarded = false,
    this.isDeleted = false,
    this.deletedFor = const [],
  });

  bool get hasImage =>
      !isDeleted &&
      type == MessageType.image &&
      ((imageBase64 != null && imageBase64!.isNotEmpty) ||
          (imageUrl != null && imageUrl!.isNotEmpty));

  String get summaryText {
    if (isDeleted) return 'Pesan ini telah dihapus';
    if (type == MessageType.image) {
      return text.isNotEmpty ? '📷 $text' : '📷 Foto';
    }
    return text;
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map, String id) {
    final rawTs = map['timestamp'];
    DateTime parsedTs = DateTime.now();
    if (rawTs is String) {
      parsedTs = DateTime.tryParse(rawTs)?.toLocal() ?? DateTime.now();
    } else if (rawTs is DateTime) {
      parsedTs = rawTs;
    } else if (rawTs is int) {
      parsedTs = DateTime.fromMillisecondsSinceEpoch(rawTs);
    }

    final rawReply = map['replyTo'];
    ReplyToMessage? parsedReply;
    if (rawReply is Map<String, dynamic>) {
      parsedReply = ReplyToMessage.fromMap(rawReply);
    }

    return ChatMessage(
      id: id,
      chatId: (map['chatId'] as String?) ?? '',
      senderId: (map['senderId'] as String?) ?? '',
      text: (map['text'] as String?) ?? '',
      timestamp: parsedTs,
      status: MessageStatus.fromString(map['status'] as String?),
      type: MessageType.fromString(map['type'] as String?),
      imageBase64: map['imageBase64'] as String?,
      imageUrl: map['imageUrl'] as String?,
      replyTo: parsedReply,
      isForwarded: (map['isForwarded'] as bool?) ?? false,
      isDeleted: (map['isDeleted'] as bool?) ?? false,
      deletedFor: List<String>.from(map['deletedFor'] ?? const []),
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage.fromMap(json, (json['id'] as String?) ?? '');
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'chatId': chatId,
      'senderId': senderId,
      'text': text,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'status': status.name,
      'type': type.name,
      'imageBase64': ?imageBase64,
      'imageUrl': ?imageUrl,
      if (replyTo != null) 'replyTo': replyTo!.toMap(),
      'isForwarded': isForwarded,
      'isDeleted': isDeleted,
      'deletedFor': deletedFor,
    };
  }

  Map<String, dynamic> toJson() => toMap();

  ChatMessage copyWith({
    String? text,
    MessageStatus? status,
    MessageType? type,
    String? imageBase64,
    bool clearImageBase64 = false,
    String? imageUrl,
    bool clearImageUrl = false,
    ReplyToMessage? replyTo,
    bool clearReplyTo = false,
    bool? isForwarded,
    bool? isDeleted,
    List<String>? deletedFor,
  }) {
    return ChatMessage(
      id: id,
      chatId: chatId,
      senderId: senderId,
      text: text ?? this.text,
      timestamp: timestamp,
      status: status ?? this.status,
      type: type ?? this.type,
      imageBase64: clearImageBase64 ? null : (imageBase64 ?? this.imageBase64),
      imageUrl: clearImageUrl ? null : (imageUrl ?? this.imageUrl),
      replyTo: clearReplyTo ? null : (replyTo ?? this.replyTo),
      isForwarded: isForwarded ?? this.isForwarded,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedFor: deletedFor ?? this.deletedFor,
    );
  }
}
