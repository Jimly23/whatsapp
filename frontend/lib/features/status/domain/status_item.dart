import 'package:cloud_firestore/cloud_firestore.dart';

enum StatusType {
  text,
  image;

  static StatusType fromString(String? value) {
    return StatusType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => StatusType.text,
    );
  }
}

class StatusItem {
  final String id;
  final String userId;
  final String userName;
  final String? userAvatarUrl;
  final StatusType type;
  final String text;
  final String? imageBase64;
  final int backgroundColor;
  final DateTime createdAt;
  final DateTime expiresAt;
  final List<String> viewedBy;

  const StatusItem({
    required this.id,
    required this.userId,
    required this.userName,
    this.userAvatarUrl,
    required this.type,
    this.text = '',
    this.imageBase64,
    this.backgroundColor = 0xFF075E54,
    required this.createdAt,
    required this.expiresAt,
    this.viewedBy = const [],
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  bool isViewedBy(String uid) => viewedBy.contains(uid);

  factory StatusItem.fromMap(Map<String, dynamic> map, String id) {
    DateTime parseDate(dynamic raw, DateTime fallback) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      return fallback;
    }

    final now = DateTime.now();
    final created = parseDate(map['createdAt'], now);
    final expires = parseDate(
      map['expiresAt'],
      created.add(const Duration(hours: 24)),
    );

    return StatusItem(
      id: id,
      userId: (map['userId'] as String?) ?? '',
      userName: (map['userName'] as String?) ?? 'Pengguna',
      userAvatarUrl: map['userAvatarUrl'] as String?,
      type: StatusType.fromString(map['type'] as String?),
      text: (map['text'] as String?) ?? '',
      imageBase64: map['imageBase64'] as String?,
      backgroundColor: (map['backgroundColor'] as num?)?.toInt() ?? 0xFF075E54,
      createdAt: created,
      expiresAt: expires,
      viewedBy: List<String>.from(map['viewedBy'] ?? const []),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'userName': userName,
      if (userAvatarUrl != null) 'userAvatarUrl': userAvatarUrl,
      'type': type.name,
      'text': text,
      if (imageBase64 != null) 'imageBase64': imageBase64,
      'backgroundColor': backgroundColor,
      'createdAt': Timestamp.fromDate(createdAt),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'viewedBy': viewedBy,
    };
  }

  StatusItem copyWith({
    List<String>? viewedBy,
  }) {
    return StatusItem(
      id: id,
      userId: userId,
      userName: userName,
      userAvatarUrl: userAvatarUrl,
      type: type,
      text: text,
      imageBase64: imageBase64,
      backgroundColor: backgroundColor,
      createdAt: createdAt,
      expiresAt: expiresAt,
      viewedBy: viewedBy ?? this.viewedBy,
    );
  }
}

class UserStatusGroup {
  final String userId;
  final String userName;
  final String? userAvatarUrl;
  final List<StatusItem> items;

  const UserStatusGroup({
    required this.userId,
    required this.userName,
    this.userAvatarUrl,
    required this.items,
  });

  bool hasUnviewed(String currentUserId) =>
      items.any((item) => !item.isViewedBy(currentUserId));

  DateTime get latestAt => items.last.createdAt;
}
