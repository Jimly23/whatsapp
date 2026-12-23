import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../auth/domain/app_user.dart';
import '../domain/status_item.dart';

abstract class StatusRepository {
  Stream<List<StatusItem>> watchActiveStatuses();
  Future<void> createTextStatus({
    required AppUser user,
    required String text,
    required int backgroundColor,
  });
  Future<void> createImageStatus({
    required AppUser user,
    required String imageBase64,
    String caption = '',
  });
  Future<void> markAsViewed(String statusId, String viewerId);
  Future<void> deleteStatus(String statusId);
}

class FirestoreStatusRepository implements StatusRepository {
  final FirebaseFirestore _firestore;

  FirestoreStatusRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<StatusItem>> watchActiveStatuses() {
    return _firestore
        .collection('statuses')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) {
      final now = DateTime.now();
      return snap.docs
          .map((doc) => StatusItem.fromMap(doc.data(), doc.id))
          .where((item) => item.expiresAt.isAfter(now))
          .toList();
    });
  }

  @override
  Future<void> createTextStatus({
    required AppUser user,
    required String text,
    required int backgroundColor,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final now = DateTime.now();
    await _firestore.collection('statuses').add({
      'userId': user.uid,
      'userName': user.displayName,
      if (user.avatarUrl != null) 'userAvatarUrl': user.avatarUrl,
      'type': StatusType.text.name,
      'text': trimmed,
      'backgroundColor': backgroundColor,
      'createdAt': Timestamp.fromDate(now),
      'expiresAt': Timestamp.fromDate(now.add(const Duration(hours: 24))),
      'viewedBy': <String>[],
    });
  }

  @override
  Future<void> createImageStatus({
    required AppUser user,
    required String imageBase64,
    String caption = '',
  }) async {
    if (imageBase64.isEmpty) return;

    final now = DateTime.now();
    await _firestore.collection('statuses').add({
      'userId': user.uid,
      'userName': user.displayName,
      if (user.avatarUrl != null) 'userAvatarUrl': user.avatarUrl,
      'type': StatusType.image.name,
      'text': caption.trim(),
      'imageBase64': imageBase64,
      'backgroundColor': 0xFF000000,
      'createdAt': Timestamp.fromDate(now),
      'expiresAt': Timestamp.fromDate(now.add(const Duration(hours: 24))),
      'viewedBy': <String>[],
    });
  }

  @override
  Future<void> markAsViewed(String statusId, String viewerId) async {
    await _firestore.collection('statuses').doc(statusId).update({
      'viewedBy': FieldValue.arrayUnion([viewerId]),
    });
  }

  @override
  Future<void> deleteStatus(String statusId) async {
    await _firestore.collection('statuses').doc(statusId).delete();
  }
}

/// In-memory demo status repository used when Firebase is not configured.
class MockStatusRepository implements StatusRepository {
  final _controller = StreamController<List<StatusItem>>.broadcast();

  final List<StatusItem> _statuses = [
    StatusItem(
      id: 'st_budi_1',
      userId: 'user_budi',
      userName: 'Budi Santoso',
      type: StatusType.text,
      text: 'Semangat ngoding Flutter hari ini! 🚀',
      backgroundColor: 0xFF075E54,
      createdAt: DateTime.now().subtract(const Duration(minutes: 35)),
      expiresAt: DateTime.now().add(const Duration(hours: 23)),
      viewedBy: const [],
    ),
    StatusItem(
      id: 'st_budi_2',
      userId: 'user_budi',
      userName: 'Budi Santoso',
      type: StatusType.text,
      text: 'Ngopi dulu sebelum lanjut coding ☕',
      backgroundColor: 0xFF512DA8,
      createdAt: DateTime.now().subtract(const Duration(minutes: 15)),
      expiresAt: DateTime.now().add(const Duration(hours: 23)),
      viewedBy: const [],
    ),
    StatusItem(
      id: 'st_siti_1',
      userId: 'user_siti',
      userName: 'Siti Rahma',
      type: StatusType.text,
      text: 'Desain UI baru hampir selesai ✨',
      backgroundColor: 0xFFC2185B,
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      expiresAt: DateTime.now().add(const Duration(hours: 22)),
      viewedBy: const ['demo_me'],
    ),
  ];

  List<StatusItem> _activeSorted() {
    final now = DateTime.now();
    return _statuses.where((s) => s.expiresAt.isAfter(now)).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Stream<List<StatusItem>> watchActiveStatuses() async* {
    yield _activeSorted();
    yield* _controller.stream.map((_) => _activeSorted());
  }

  @override
  Future<void> createTextStatus({
    required AppUser user,
    required String text,
    required int backgroundColor,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final now = DateTime.now();
    _statuses.add(StatusItem(
      id: 'st_${now.microsecondsSinceEpoch}',
      userId: user.uid,
      userName: user.displayName,
      userAvatarUrl: user.avatarUrl,
      type: StatusType.text,
      text: trimmed,
      backgroundColor: backgroundColor,
      createdAt: now,
      expiresAt: now.add(const Duration(hours: 24)),
    ));
    _controller.add(_statuses);
  }

  @override
  Future<void> createImageStatus({
    required AppUser user,
    required String imageBase64,
    String caption = '',
  }) async {
    if (imageBase64.isEmpty) return;
    final now = DateTime.now();
    _statuses.add(StatusItem(
      id: 'st_${now.microsecondsSinceEpoch}',
      userId: user.uid,
      userName: user.displayName,
      userAvatarUrl: user.avatarUrl,
      type: StatusType.image,
      text: caption.trim(),
      imageBase64: imageBase64,
      backgroundColor: 0xFF000000,
      createdAt: now,
      expiresAt: now.add(const Duration(hours: 24)),
    ));
    _controller.add(_statuses);
  }

  @override
  Future<void> markAsViewed(String statusId, String viewerId) async {
    final index = _statuses.indexWhere((s) => s.id == statusId);
    if (index == -1) return;
    final old = _statuses[index];
    if (!old.viewedBy.contains(viewerId)) {
      _statuses[index] = old.copyWith(
        viewedBy: [...old.viewedBy, viewerId],
      );
      _controller.add(_statuses);
    }
  }

  @override
  Future<void> deleteStatus(String statusId) async {
    _statuses.removeWhere((s) => s.id == statusId);
    _controller.add(_statuses);
  }
}
