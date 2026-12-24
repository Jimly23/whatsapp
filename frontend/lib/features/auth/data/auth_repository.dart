import 'dart:async';
import '../../../core/network/api_client.dart';
import '../../../core/network/ws_service.dart';
import '../domain/app_user.dart';

abstract class AuthRepository {
  Stream<AppUser?> authStateChanges();
  Future<AppUser?> getCurrentUser();
  Future<AppUser> signInWithEmail(String email, String password);
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    required String displayName,
  });
  Future<void> updateOnlineStatus(bool isOnline);
  Future<void> updateProfile({String? displayName, String? about});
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
  Future<AppUser> signInWithEmail(String email, String password) async {
    final data = await _api.post(
      '/api/auth/login',
      body: {
        'email': email.trim(),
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
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final data = await _api.post(
      '/api/auth/register',
      body: {
        'email': email.trim(),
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
  Future<void> updateProfile({String? displayName, String? about}) async {
    if (!_api.hasToken || _currentUser == null) return;
    final body = <String, dynamic>{};
    if (displayName != null && displayName.trim().isNotEmpty) {
      body['displayName'] = displayName.trim();
    }
    if (about != null) {
      body['about'] = about.trim();
    }
    if (body.isEmpty) return;

    final data =
        await _api.patch('/api/users/me', body: body) as Map<String, dynamic>;
    _currentUser = AppUser.fromJson(data);
    _controller.add(_currentUser);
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
      email: 'demo@whatsapp.clone',
      displayName: 'Anda (Demo)',
      about: 'Sedang membangun WhatsApp Clone dengan Flutter & Rust',
      isOnline: true,
      lastSeen: DateTime.now(),
    ),
    AppUser(
      uid: 'user_budi',
      email: 'budi@example.com',
      displayName: 'Budi Santoso',
      about: 'Available',
      isOnline: true,
      lastSeen: DateTime.now(),
    ),
    AppUser(
      uid: 'user_siti',
      email: 'siti@example.com',
      displayName: 'Siti Rahma',
      about: 'Sibuk kerja dulu ya',
      isOnline: false,
      lastSeen: DateTime.now().subtract(const Duration(minutes: 25)),
    ),
    AppUser(
      uid: 'user_andi',
      email: 'andi@example.com',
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
  Future<AppUser> signInWithEmail(String email, String password) async {
    await Future.delayed(const Duration(milliseconds: 350));
    if (email.trim().isEmpty || password.length < 6) {
      throw Exception('Email harus valid dan password minimal 6 karakter.');
    }
    _currentUser = demoUsers.first.copyWith(
      displayName: email.split('@').first,
      isOnline: true,
      lastSeen: DateTime.now(),
    );
    _controller.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    await Future.delayed(const Duration(milliseconds: 350));
    if (email.trim().isEmpty ||
        password.length < 6 ||
        displayName.trim().isEmpty) {
      throw Exception('Lengkapi nama, email, dan password (min. 6 karakter).');
    }
    _currentUser = AppUser(
      uid: 'demo_me',
      email: email.trim(),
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
  Future<void> updateProfile({String? displayName, String? about}) async {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(
        displayName: displayName,
        about: about,
      );
      _controller.add(_currentUser);
    }
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }
}
