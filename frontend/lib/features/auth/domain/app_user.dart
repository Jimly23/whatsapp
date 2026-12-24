class AppUser {
  final String uid;
  final String phoneNumber;
  final String displayName;
  final String about;
  final String? avatarUrl;
  final bool isOnline;
  final DateTime? lastSeen;

  const AppUser({
    required this.uid,
    required this.phoneNumber,
    required this.displayName,
    this.about = 'Hey there! I am using YouChat.',
    this.avatarUrl,
    this.isOnline = false,
    this.lastSeen,
  });

  factory AppUser.fromMap(Map<String, dynamic> map, String uid) {
    final rawLastSeen = map['lastSeen'];
    DateTime? parsedLastSeen;
    if (rawLastSeen is String) {
      parsedLastSeen = DateTime.tryParse(rawLastSeen)?.toLocal();
    } else if (rawLastSeen is DateTime) {
      parsedLastSeen = rawLastSeen;
    } else if (rawLastSeen is int) {
      parsedLastSeen = DateTime.fromMillisecondsSinceEpoch(rawLastSeen);
    }

    return AppUser(
      uid: uid,
      phoneNumber: (map['phoneNumber'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? 'User',
      about: (map['about'] as String?) ?? 'Hey there! I am using YouChat.',
      avatarUrl: map['avatarUrl'] as String?,
      isOnline: (map['isOnline'] as bool?) ?? false,
      lastSeen: parsedLastSeen,
    );
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser.fromMap(json, (json['uid'] as String?) ?? '');
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'phoneNumber': phoneNumber,
      'displayName': displayName,
      'about': about,
      'avatarUrl': avatarUrl,
      'isOnline': isOnline,
      'lastSeen': lastSeen?.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toJson() => toMap();

  AppUser copyWith({
    String? displayName,
    String? about,
    String? avatarUrl,
    bool clearAvatar = false,
    bool? isOnline,
    DateTime? lastSeen,
  }) {
    return AppUser(
      uid: uid,
      phoneNumber: phoneNumber,
      displayName: displayName ?? this.displayName,
      about: about ?? this.about,
      avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
      isOnline: isOnline ?? this.isOnline,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }
}
