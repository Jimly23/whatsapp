import 'package:cloud_firestore/cloud_firestore.dart';

class AppUser {
  final String uid;
  final String email;
  final String displayName;
  final String about;
  final String? avatarUrl;
  final bool isOnline;
  final DateTime? lastSeen;

  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    this.about = 'Hey there! I am using WhatsApp Clone.',
    this.avatarUrl,
    this.isOnline = false,
    this.lastSeen,
  });

  factory AppUser.fromMap(Map<String, dynamic> map, String uid) {
    final rawLastSeen = map['lastSeen'];
    DateTime? parsedLastSeen;
    if (rawLastSeen is Timestamp) {
      parsedLastSeen = rawLastSeen.toDate();
    } else if (rawLastSeen is DateTime) {
      parsedLastSeen = rawLastSeen;
    }

    return AppUser(
      uid: uid,
      email: (map['email'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? 'User',
      about: (map['about'] as String?) ?? 'Hey there! I am using WhatsApp Clone.',
      avatarUrl: map['avatarUrl'] as String?,
      isOnline: (map['isOnline'] as bool?) ?? false,
      lastSeen: parsedLastSeen,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'email': email,
      'displayName': displayName,
      'about': about,
      'avatarUrl': avatarUrl,
      'isOnline': isOnline,
      'lastSeen': lastSeen != null ? Timestamp.fromDate(lastSeen!) : FieldValue.serverTimestamp(),
    };
  }

  AppUser copyWith({
    String? displayName,
    String? about,
    String? avatarUrl,
    bool? isOnline,
    DateTime? lastSeen,
  }) {
    return AppUser(
      uid: uid,
      email: email,
      displayName: displayName ?? this.displayName,
      about: about ?? this.about,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isOnline: isOnline ?? this.isOnline,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }
}
