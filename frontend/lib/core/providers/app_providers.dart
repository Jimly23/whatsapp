import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/domain/app_user.dart';
import '../../features/chat/data/chat_repository.dart';
import '../../features/chat/domain/chat_message.dart';
import '../../features/chat/domain/chat_thread.dart';
import '../../features/status/data/status_repository.dart';
import '../../features/status/domain/status_item.dart';

/// Overridden in main.dart based on whether Firebase.initializeApp succeeded.
final isFirebaseConfiguredProvider = Provider<bool>((ref) => false);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final isFirebaseReady = ref.watch(isFirebaseConfiguredProvider);
  if (isFirebaseReady) {
    return FirebaseAuthRepository();
  }
  return MockAuthRepository();
});

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final isFirebaseReady = ref.watch(isFirebaseConfiguredProvider);
  if (isFirebaseReady) {
    return FirestoreChatRepository();
  }
  final repo = MockChatRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

final statusRepositoryProvider = Provider<StatusRepository>((ref) {
  final isFirebaseReady = ref.watch(isFirebaseConfiguredProvider);
  if (isFirebaseReady) {
    return FirestoreStatusRepository();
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
