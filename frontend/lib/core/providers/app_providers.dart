import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/domain/app_user.dart';
import '../../features/chat/data/chat_repository.dart';
import '../../features/chat/domain/chat_message.dart';
import '../../features/chat/domain/chat_thread.dart';
import '../../features/status/data/status_repository.dart';
import '../../features/status/domain/status_item.dart';
import '../network/api_client.dart';
import '../network/api_config.dart';
import '../network/ws_service.dart';

/// Base URL for the Rust backend API, supplied via `--dart-define=API_BASE_URL=...`.
/// Overridden in tests when needed.
final apiBaseUrlProvider = Provider<String>((ref) => ApiConfig.normalizedBaseUrl);

/// True when `API_BASE_URL` is configured (Rust backend mode); false runs Demo Mode.
final isBackendConfiguredProvider = Provider<bool>((ref) {
  final url = ref.watch(apiBaseUrlProvider);
  return url.trim().isNotEmpty;
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final baseUrl = ref.watch(apiBaseUrlProvider);
  final client = ApiClient(baseUrl: baseUrl);
  ref.onDispose(client.dispose);
  return client;
});

final wsServiceProvider = Provider<WebSocketService>((ref) {
  final baseUrl = ref.watch(apiBaseUrlProvider);
  final ws = WebSocketService(baseUrl: baseUrl);
  ref.onDispose(ws.dispose);
  return ws;
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final useBackend = ref.watch(isBackendConfiguredProvider);
  if (useBackend) {
    final repo = ApiAuthRepository(
      apiClient: ref.watch(apiClientProvider),
      wsService: ref.watch(wsServiceProvider),
    );
    ref.onDispose(repo.dispose);
    return repo;
  }
  return MockAuthRepository();
});

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final useBackend = ref.watch(isBackendConfiguredProvider);
  if (useBackend) {
    final repo = ApiChatRepository(
      apiClient: ref.watch(apiClientProvider),
      wsService: ref.watch(wsServiceProvider),
    );
    ref.onDispose(repo.dispose);
    return repo;
  }
  final repo = MockChatRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

final statusRepositoryProvider = Provider<StatusRepository>((ref) {
  final useBackend = ref.watch(isBackendConfiguredProvider);
  if (useBackend) {
    final repo = ApiStatusRepository(
      apiClient: ref.watch(apiClientProvider),
      wsService: ref.watch(wsServiceProvider),
    );
    ref.onDispose(repo.dispose);
    return repo;
  }
  return MockStatusRepository();
});

final authStateProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

final chatListProvider = StreamProvider<List<ChatThread>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return const Stream.empty();
  return ref.watch(chatRepositoryProvider).watchUserChats(user.uid);
});

final chatThreadProvider =
    StreamProvider.family<ChatThread?, String>((ref, chatId) {
  return ref.watch(chatRepositoryProvider).watchChat(chatId);
});

final contactsProvider = StreamProvider<List<AppUser>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return const Stream.empty();
  return ref.watch(chatRepositoryProvider).watchAllUsers(user.uid);
});

final messagesProvider =
    StreamProvider.family<List<ChatMessage>, String>((ref, chatId) {
  return ref.watch(chatRepositoryProvider).watchMessages(chatId);
});

final userProfileProvider =
    StreamProvider.family<AppUser?, String>((ref, userId) {
  return ref.watch(chatRepositoryProvider).watchUser(userId);
});

final statusListProvider = StreamProvider<List<StatusItem>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return const Stream.empty();
  return ref.watch(statusRepositoryProvider).watchActiveStatuses();
});
