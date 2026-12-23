import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/presentation/profile_screen.dart';
import '../domain/chat_thread.dart';
import 'chat_room_screen.dart';
import 'contacts_screen.dart';

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  bool _isSearching = false;
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(authStateProvider).value;
    final chatsAsync = ref.watch(chatListProvider);

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                cursorColor: Colors.white,
                decoration: const InputDecoration(
                  hintText: 'Cari obrolan...',
                  hintStyle: TextStyle(color: Colors.white70),
                  filled: false,
                  border: InputBorder.none,
                ),
                onChanged: (val) =>
                    setState(() => _searchQuery = val.toLowerCase()),
              )
            : const Text(
                'WhatsApp',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 21),
              ),
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) _searchQuery = '';
              });
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'profile') {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ProfileScreen()),
                );
              } else if (value == 'logout') {
                await ref.read(authRepositoryProvider).signOut();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'profile',
                child: Text('Profil Saya'),
              ),
              PopupMenuItem(
                value: 'logout',
                child: Text('Keluar'),
              ),
            ],
          ),
        ],
      ),
      body: chatsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Gagal memuat obrolan: $err')),
        data: (chats) {
          if (chats.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.chat_outlined,
                      size: 64,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Belum ada percakapan',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tekan tombol chat di kanan bawah untuk memulai obrolan baru.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            itemCount: chats.length,
            separatorBuilder: (_, _) => const Divider(
              height: 1,
              indent: 76,
            ),
            itemBuilder: (context, index) {
              final chat = chats[index];
              return _ChatThreadTile(
                chat: chat,
                currentUserId: currentUser?.uid ?? '',
                searchQuery: _searchQuery,
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ContactsScreen()),
          );
        },
        child: const Icon(Icons.chat),
      ),
    );
  }
}

class _ChatThreadTile extends ConsumerWidget {
  final ChatThread chat;
  final String currentUserId;
  final String searchQuery;

  const _ChatThreadTile({
    required this.chat,
    required this.currentUserId,
    required this.searchQuery,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final otherUserId = chat.otherParticipantId(currentUserId);
    final otherUser = ref.watch(userProfileProvider(otherUserId)).value;
    final displayName = otherUser?.displayName ?? 'Pengguna';

    if (searchQuery.isNotEmpty &&
        !displayName.toLowerCase().contains(searchQuery) &&
        !chat.lastMessage.toLowerCase().contains(searchQuery)) {
      return const SizedBox.shrink();
    }

    final unreadCount = chat.unreadCountFor(currentUserId);

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: UserAvatar(
        name: displayName,
        avatarUrl: otherUser?.avatarUrl,
        radius: 26,
        showOnlineDot: true,
        isOnline: otherUser?.isOnline ?? false,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              displayName,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            DateFormatter.formatChatListDate(chat.lastMessageTime),
            style: TextStyle(
              fontSize: 12,
              color: unreadCount > 0
                  ? AppColors.accentGreen
                  : Colors.grey.shade600,
              fontWeight:
                  unreadCount > 0 ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            if (chat.lastMessageSenderId == currentUserId &&
                chat.lastMessage.isNotEmpty) ...[
              const Icon(Icons.done_all, size: 16, color: AppColors.greyTick),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: Text(
                chat.lastMessage.isEmpty
                    ? 'Mulai percakapan...'
                    : chat.lastMessage,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 14,
                ),
              ),
            ),
            if (unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accentGreen,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ChatRoomScreen(
              chatId: chat.id,
              otherUserId: otherUserId,
              initialTitle: displayName,
            ),
          ),
        );
      },
    );
  }
}
