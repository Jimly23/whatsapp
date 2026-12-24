import 'dart:async';
import 'dart:convert';
import '../../../core/network/api_client.dart';
import '../../../core/network/ws_service.dart';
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

/// StatusRepository backed by the Rust REST + WebSocket API.
class ApiStatusRepository implements StatusRepository {
  final ApiClient _api;
  final WebSocketService _ws;
  final _controller = StreamController<List<StatusItem>>.broadcast();
  final List<StatusItem> _statuses = [];
  StreamSubscription<Map<String, dynamic>>? _wsSubscription;

  ApiStatusRepository({
    required ApiClient apiClient,
    required WebSocketService wsService,
  })  : _api = apiClient,
        _ws = wsService {
    _wsSubscription = _ws.events.listen(_handleWsEvent);
  }

  void _handleWsEvent(Map<String, dynamic> payload) {
    final event = payload['event'] as String?;
    switch (event) {
      case 'status:new':
        final raw = payload['status'];
        if (raw is Map<String, dynamic>) {
          final item = StatusItem.fromJson(raw);
          if (!_statuses.any((s) => s.id == item.id)) {
            _statuses.add(item);
            _controller.add(_activeSorted());
          }
        }
        break;
      case 'status:viewed':
        final statusId = payload['statusId'] as String?;
        final viewerId = payload['viewerId'] as String?;
        if (statusId == null || viewerId == null) return;
        final idx = _statuses.indexWhere((s) => s.id == statusId);
        if (idx != -1 && !_statuses[idx].viewedBy.contains(viewerId)) {
          _statuses[idx] = _statuses[idx].copyWith(
            viewedBy: [..._statuses[idx].viewedBy, viewerId],
          );
          _controller.add(_activeSorted());
        }
        break;
      case 'status:deleted':
        final statusId = payload['statusId'] as String?;
        if (statusId == null) return;
        _statuses.removeWhere((s) => s.id == statusId);
        _controller.add(_activeSorted());
        break;
    }
  }

  List<StatusItem> _activeSorted() {
    final now = DateTime.now();
    return _statuses.where((s) => s.expiresAt.isAfter(now)).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  Future<void> _fetchStatuses() async {
    final data = await _api.get('/api/statuses') as List<dynamic>;
    _statuses
      ..clear()
      ..addAll(data.whereType<Map<String, dynamic>>().map(StatusItem.fromJson));
    _controller.add(_activeSorted());
  }

  @override
  Stream<List<StatusItem>> watchActiveStatuses() async* {
    if (_statuses.isNotEmpty) {
      yield _activeSorted();
    }
    try {
      await _fetchStatuses();
    } catch (_) {
      // Keep cached statuses on transient error
    }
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
    await _api.post(
      '/api/statuses',
      body: {
        'type': StatusType.text.name,
        'text': trimmed,
        'backgroundColor': backgroundColor,
      },
    );
  }

  @override
  Future<void> createImageStatus({
    required AppUser user,
    required String imageBase64,
    String caption = '',
  }) async {
    if (imageBase64.isEmpty) return;
    final bytes = base64Decode(imageBase64);
    final imageUrl = await _api.uploadImage(
      bytes,
      filename: 'status_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await _api.post(
      '/api/statuses',
      body: {
        'type': StatusType.image.name,
        'text': caption.trim(),
        'imageUrl': imageUrl,
        'backgroundColor': 0xFF000000,
      },
    );
  }

  @override
  Future<void> markAsViewed(String statusId, String viewerId) async {
    await _api.post('/api/statuses/$statusId/view');
  }

  @override
  Future<void> deleteStatus(String statusId) async {
    await _api.delete('/api/statuses/$statusId');
  }

  void dispose() {
    _wsSubscription?.cancel();
    _controller.close();
  }
}

/// In-memory demo status repository used when API_BASE_URL is not configured.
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
