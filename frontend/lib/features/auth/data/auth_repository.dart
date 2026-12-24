import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import '../../../core/network/api_client.dart';
import '../../../core/network/ws_service.dart';
import '../domain/app_user.dart';

abstract class AuthRepository {
  Stream<AppUser?> authStateChanges();
  Future<AppUser?> getCurrentUser();
  Future<AppUser> signInWithPhone(String phoneNumber, String password);
  Future<AppUser> registerWithPhone({
    required String phoneNumber,
    required String password,
    required String displayName,
  });
  Future<void> updateOnlineStatus(bool isOnline);
  Future<void> updateProfile({
    String? displayName,
    String? about,
    String? avatarUrl,
    bool clearAvatar = false,
  });
  Future<String> uploadProfilePhoto(
    Uint8List bytes, {
    String filename = 'avatar.jpg',
  });
  Future<void> signOut();
}

/// AuthRepository backed by the Rust (Axum + SQLite + JWT + WebSocket) API.
class ApiAuthRepository implements AuthRepository {
  final ApiClient _api;
  final WebSocketService _ws;
  final _controller = StreamController<AppUser?>.broadcast();

  AppUser? _currentUser;
  bool _initialized = false;

  ApiAuthRepository({
    required ApiClient apiClient,
    required WebSocketService wsService,
  })  : _api = apiClient,
        _ws = wsService;

  Future<AppUser?> _ensureInitialized() async {
    if (_initialized) return _currentUser;
    _initialized = true;

    final token = await _api.loadToken();
    if (token == null || token.isEmpty) {
      _currentUser = null;
      return null;
    }

    try {
      final data = await _api.get('/api/auth/me') as Map<String, dynamic>;
      _currentUser = AppUser.fromJson(data);
      _ws.connect(token);
      return _currentUser;
    } catch (_) {
      await _api.clearToken();
      _currentUser = null;
      return null;
    }
  }

  @override
  Stream<AppUser?> authStateChanges() async* {
    final user = await _ensureInitialized();
    yield user;
    yield* _controller.stream;
  }

  @override
  Future<AppUser?> getCurrentUser() async {
    return _ensureInitialized();
  }

  @override
  Future<AppUser> signInWithPhone(String phoneNumber, String password) async {
    final data = await _api.post(
      '/api/auth/login',
      body: {
        'phoneNumber': phoneNumber.trim(),
        'password': password,
      },
    ) as Map<String, dynamic>;

    final token = data['token'] as String;
    final user = AppUser.fromJson(data['user'] as Map<String, dynamic>);

    await _api.saveToken(token);
    _currentUser = user;
    _initialized = true;
    _ws.connect(token);
    _controller.add(_currentUser);
    return user;
  }

  @override
  Future<AppUser> registerWithPhone({
    required String phoneNumber,
    required String password,
    required String displayName,
  }) async {
    final data = await _api.post(
      '/api/auth/register',
      body: {
        'phoneNumber': phoneNumber.trim(),
        'password': password,
        'displayName': displayName.trim(),
      },
    ) as Map<String, dynamic>;

    final token = data['token'] as String;
    final user = AppUser.fromJson(data['user'] as Map<String, dynamic>);

    await _api.saveToken(token);
    _currentUser = user;
    _initialized = true;
    _ws.connect(token);
    _controller.add(_currentUser);
    return user;
  }

  @override
  Future<void> updateOnlineStatus(bool isOnline) async {
    if (!_api.hasToken || _currentUser == null) return;
    try {
      await _api.patch(
        '/api/users/me/presence',
        body: {'isOnline': isOnline},
      );
      _currentUser = _currentUser!.copyWith(
        isOnline: isOnline,
        lastSeen: DateTime.now(),
      );
      _controller.add(_currentUser);
    } catch (_) {
      // Ignore transient lifecycle presence errors
    }
  }

  @override
  Future<void> updateProfile({
    String? displayName,
    String? about,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    if (!_api.hasToken || _currentUser == null) return;
    final body = <String, dynamic>{};
    if (displayName != null && displayName.trim().isNotEmpty) {
      body['displayName'] = displayName.trim();
    }
    if (about != null) {
      body['about'] = about.trim();
    }
    if (clearAvatar) {
      body['avatarUrl'] = '';
    } else if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
      body['avatarUrl'] = avatarUrl.trim();
    }
    if (body.isEmpty) return;

    final data =
        await _api.patch('/api/users/me', body: body) as Map<String, dynamic>;
    _currentUser = AppUser.fromJson(data);
    _controller.add(_currentUser);
  }

  @override
  Future<String> uploadProfilePhoto(
    Uint8List bytes, {
    String filename = 'avatar.jpg',
  }) async {
    return _api.uploadImage(bytes, filename: filename);
  }

  @override
  Future<void> signOut() async {
    if (_api.hasToken) {
      try {
        await _api.post('/api/auth/logout');
      } catch (_) {
        // Proceed with local sign-out even if network call fails
      }
    }
    _ws.disconnect();
    await _api.clearToken();
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

/// In-memory demo auth repository used when API_BASE_URL is not configured.
class MockAuthRepository implements AuthRepository {
  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _currentUser;

  static final List<AppUser> demoUsers = [
    AppUser(
      uid: 'demo_me',
      phoneNumber: '+6281200000000',
      displayName: 'Anda (Demo)',
      about: 'Sedang menggunakan YouChat dengan Flutter & Rust',
      isOnline: true,
      lastSeen: DateTime.now(),
    ),
    AppUser(
      uid: 'user_budi',
      phoneNumber: '+6281234567891',
      displayName: 'Budi Santoso',
      about: 'Available',
      isOnline: true,
      lastSeen: DateTime.now(),
    ),
    AppUser(
      uid: 'user_siti',
      phoneNumber: '+6281234567892',
      displayName: 'Siti Rahma',
      about: 'Sibuk kerja dulu ya',
      isOnline: false,
      lastSeen: DateTime.now().subtract(const Duration(minutes: 25)),
    ),
    AppUser(
      uid: 'user_andi',
      phoneNumber: '+6281234567893',
      displayName: 'Andi Wijaya',
      about: 'Flutter & Rust Developer',
      isOnline: false,
      lastSeen: DateTime.now().subtract(const Duration(hours: 3)),
    ),
  ];

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _currentUser;
    yield* _controller.stream;
  }

  @override
  Future<AppUser?> getCurrentUser() async => _currentUser;

  @override
  Future<AppUser> signInWithPhone(String phoneNumber, String password) async {
    await Future.delayed(const Duration(milliseconds: 350));
    final digits = phoneNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8 || password.length < 6) {
      throw Exception(
          'Nomor HP minimal 8 digit dan password minimal 6 karakter.');
    }
    _currentUser = demoUsers.first.copyWith(
      displayName: 'Anda (${phoneNumber.trim()})',
      isOnline: true,
      lastSeen: DateTime.now(),
    );
    _controller.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<AppUser> registerWithPhone({
    required String phoneNumber,
    required String password,
    required String displayName,
  }) async {
    await Future.delayed(const Duration(milliseconds: 350));
    final digits = phoneNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8 ||
        password.length < 6 ||
        displayName.trim().isEmpty) {
      throw Exception(
          'Lengkapi nama, nomor HP (min. 8 digit), dan password (min. 6 karakter).');
    }
    _currentUser = AppUser(
      uid: 'demo_me',
      phoneNumber: phoneNumber.trim(),
      displayName: displayName.trim(),
      isOnline: true,
      lastSeen: DateTime.now(),
    );
    _controller.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<void> updateOnlineStatus(bool isOnline) async {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(
        isOnline: isOnline,
        lastSeen: DateTime.now(),
      );
      _controller.add(_currentUser);
    }
  }

  @override
  Future<void> updateProfile({
    String? displayName,
    String? about,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(
        displayName: displayName,
        about: about,
        avatarUrl: avatarUrl,
        clearAvatar: clearAvatar,
      );
      _controller.add(_currentUser);
    }
  }

  @override
  Future<String> uploadProfilePhoto(
    Uint8List bytes, {
    String filename = 'avatar.jpg',
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }
}
