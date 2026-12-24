import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/presentation/profile_screen.dart';
import '../../calls/presentation/calls_tab.dart';
import '../../status/presentation/add_status_sheet.dart';
import '../../status/presentation/create_text_status_screen.dart';
import '../../status/presentation/status_tab.dart';
import '../domain/chat_thread.dart';
import 'chat_room_screen.dart';
import 'contacts_screen.dart';

enum _ChatFilter { all, unread, online }

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  final _picker = ImagePicker();
  final _searchController = TextEditingController();
  int _selectedTab = 0;
  bool _isTabSearching = false;
  String _searchQuery = '';
  _ChatFilter _chatFilter = _ChatFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openAddStatus() {
    showAddStatusSheet(
      context,
      onPickImage: (source) => pickAndOpenImageStatus(context, _picker, source),
    );
  }

  String _tabTitle() {
    switch (_selectedTab) {
      case 0:
        return 'YouChat';
      case 1:
        return 'Status';
      default:
        return 'Panggilan';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUser = ref.watch(authStateProvider).value;
    final currentUid = currentUser?.uid ?? '';
    final chatsAsync = ref.watch(chatListProvider);
    final statusesAsync = ref.watch(statusListProvider);

    final allChats = chatsAsync.value ?? const <ChatThread>[];
    final totalUnreadChats =
        allChats.where((c) => c.unreadCountFor(currentUid) > 0).length;

    final hasUnviewedStatus = (statusesAsync.value ?? const []).any(
      (s) => s.userId != currentUid && !s.isViewedBy(currentUid),
    );

    return Scaffold(
      appBar: AppBar(
        title: _selectedTab != 0 && _isTabSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: _selectedTab == 1
                      ? 'Cari status...'
                      : 'Cari panggilan...',
                  filled: false,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (val) =>
                    setState(() => _searchQuery = val.trim().toLowerCase()),
              )
            : Text(
                _tabTitle(),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: _selectedTab == 0 ? 23 : 22,
                  letterSpacing: -0.4,
                  color: _selectedTab == 0
                      ? (isDark ? Colors.white : AppColors.primaryGreen)
                      : (isDark ? Colors.white : AppColors.textPrimaryLight),
                ),
              ),
        actions: [
          if (_selectedTab == 0)
            IconButton(
              tooltip: 'Tambah status',
              icon: const Icon(Icons.camera_alt_outlined),
              onPressed: _openAddStatus,
            )
          else
            IconButton(
              tooltip: _selectedTab == 1 ? 'Cari status' : 'Cari panggilan',
              icon: Icon(_isTabSearching ? Icons.close : Icons.search),
              onPressed: () {
                setState(() {
                  _isTabSearching = !_isTabSearching;
                  if (!_isTabSearching) {
                    _searchQuery = '';
                    _searchController.clear();
                  }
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
      body: _selectedTab == 0
          ? chatsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) =>
                  Center(child: Text('Gagal memuat obrolan: $err')),
              data: (chats) {
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF202C33)
                              : AppColors.searchFillLight,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: TextField(
                          controller: _searchController,
                          textAlignVertical: TextAlignVertical.center,
                          decoration: InputDecoration(
                            hintText: 'Cari obrolan atau kontak...',
                            hintStyle: TextStyle(
                              fontSize: 15,
                              color: isDark
                                  ? Colors.white54
                                  : AppColors.textSecondaryLight,
                            ),
                            prefixIcon: Icon(
                              Icons.search,
                              size: 21,
                              color: isDark
                                  ? Colors.white54
                                  : AppColors.textSecondaryLight,
                            ),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close, size: 19),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            filled: false,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 11,
                            ),
                          ),
                          onChanged: (val) => setState(
                            () => _searchQuery = val.trim().toLowerCase(),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          _FilterChipPill(
                            label: 'Semua',
                            selected: _chatFilter == _ChatFilter.all,
                            onTap: () =>
                                setState(() => _chatFilter = _ChatFilter.all),
                          ),
                          const SizedBox(width: 8),
                          _FilterChipPill(
                            label: totalUnreadChats > 0
                                ? 'Belum dibaca $totalUnreadChats'
                                : 'Belum dibaca',
                            selected: _chatFilter == _ChatFilter.unread,
                            onTap: () => setState(
                              () => _chatFilter = _ChatFilter.unread,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _FilterChipPill(
                            label: 'Online',
                            selected: _chatFilter == _ChatFilter.online,
                            onTap: () => setState(
                              () => _chatFilter = _ChatFilter.online,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: chats.isEmpty
                          ? Center(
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
                                      style: TextStyle(
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 90),
                              itemCount: chats.length,
                              itemBuilder: (context, index) {
                                final chat = chats[index];
                                return _ChatThreadTile(
                                  chat: chat,
                                  currentUserId: currentUid,
                                  searchQuery: _searchQuery,
                                  filter: _chatFilter,
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            )
          : _selectedTab == 1
              ? StatusTab(
                  searchQuery: _searchQuery,
                  onPickImageStatus: _openAddStatus,
                )
              : CallsTab(searchQuery: _searchQuery),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: isDark ? Colors.white10 : const Color(0xFFECEEF0),
              width: 1,
            ),
          ),
        ),
        child: NavigationBar(
          height: 68,
          selectedIndex: _selectedTab,
          onDestinationSelected: (index) {
            setState(() {
              _selectedTab = index;
              _isTabSearching = false;
              _searchQuery = '';
              _searchController.clear();
            });
          },
          destinations: [
            NavigationDestination(
              icon: Badge(
                isLabelVisible: totalUnreadChats > 0,
                label: Text('$totalUnreadChats'),
                backgroundColor: AppColors.primaryGreen,
                child: const Icon(Icons.chat_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: totalUnreadChats > 0,
                label: Text('$totalUnreadChats'),
                backgroundColor: AppColors.primaryGreen,
                child: const Icon(Icons.chat),
              ),
              label: 'Chat',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: hasUnviewedStatus,
                backgroundColor: AppColors.primaryGreen,
                child: const Icon(Icons.donut_large_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: hasUnviewedStatus,
                backgroundColor: AppColors.primaryGreen,
                child: const Icon(Icons.donut_large),
              ),
              label: 'Pembaruan',
            ),
            const NavigationDestination(
              icon: Icon(Icons.call_outlined),
              selectedIcon: Icon(Icons.call),
              label: 'Panggilan',
            ),
          ],
        ),
      ),
      floatingActionButton: _selectedTab == 0
          ? FloatingActionButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ContactsScreen()),
                );
              },
              child: const Icon(Icons.add_comment_outlined),
            )
          : _selectedTab == 1
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'text_status_fab',
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      backgroundColor: isDark
                          ? const Color(0xFF202C33)
                          : const Color(0xFFF0F2F5),
                      foregroundColor:
                          isDark ? Colors.white : AppColors.textPrimaryLight,
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const CreateTextStatusScreen(),
                          ),
                        );
                      },
                      child: const Icon(Icons.edit),
                    ),
                    const SizedBox(height: 14),
                    FloatingActionButton(
                      heroTag: 'image_status_fab',
                      onPressed: _openAddStatus,
                      child: const Icon(Icons.add_a_photo_outlined),
                    ),
                  ],
                )
              : FloatingActionButton(
                  heroTag: 'new_call_fab',
                  onPressed: () => showNewCallPicker(context, ref),
                  child: const Icon(Icons.add_call),
                ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = selected
        ? (isDark ? const Color(0xFF103529) : AppColors.softGreenPill)
        : Colors.transparent;
    final borderColor = selected
        ? Colors.transparent
        : (isDark ? Colors.white12 : AppColors.chipBorderLight);
    final textColor = selected
        ? (isDark ? AppColors.accentGreen : AppColors.softGreenText)
        : (isDark ? Colors.white70 : AppColors.textSecondaryLight);

    return Material(
      color: bgColor,
      shape: StadiumBorder(side: BorderSide(color: borderColor)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: textColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatThreadTile extends ConsumerWidget {
  final ChatThread chat;
  final String currentUserId;
  final String searchQuery;
  final _ChatFilter filter;

  const _ChatThreadTile({
    required this.chat,
    required this.currentUserId,
    required this.searchQuery,
    required this.filter,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final otherUserId = chat.otherParticipantId(currentUserId);
    final otherUser = ref.watch(userProfileProvider(otherUserId)).value;
    final displayName = otherUser?.displayName ?? 'Pengguna';
    final isOtherTyping = chat.isUserTyping(otherUserId);
    final unreadCount = chat.unreadCountFor(currentUserId);

    if (filter == _ChatFilter.unread && unreadCount == 0) {
      return const SizedBox.shrink();
    }
    if (filter == _ChatFilter.online && !(otherUser?.isOnline ?? false)) {
      return const SizedBox.shrink();
    }

    if (searchQuery.isNotEmpty &&
        !displayName.toLowerCase().contains(searchQuery) &&
        !chat.lastMessage.toLowerCase().contains(searchQuery)) {
      return const SizedBox.shrink();
    }

    return InkWell(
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
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            UserAvatar(
              name: displayName,
              avatarUrl: otherUser?.avatarUrl,
              radius: 26,
              showOnlineDot: true,
              isOnline: otherUser?.isOnline ?? false,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          displayName,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            color: isDark
                                ? Colors.white
                                : AppColors.textPrimaryLight,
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
                              ? AppColors.primaryGreen
                              : (isDark
                                  ? Colors.white54
                                  : AppColors.textSecondaryLight),
                          fontWeight: unreadCount > 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (!isOtherTyping &&
                          chat.lastMessageSenderId == currentUserId &&
                          chat.lastMessage.isNotEmpty) ...[
                        const Icon(
                          Icons.done_all,
                          size: 16,
                          color: AppColors.readTickBlue,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          isOtherTyping
                              ? 'sedang mengetik...'
                              : (chat.lastMessage.isEmpty
                                  ? 'Mulai percakapan...'
                                  : chat.lastMessage),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isOtherTyping
                                ? AppColors.primaryGreen
                                : (isDark
                                    ? Colors.white60
                                    : AppColors.textSecondaryLight),
                            fontStyle: isOtherTyping
                                ? FontStyle.italic
                                : FontStyle.normal,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (unreadCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          constraints: const BoxConstraints(minWidth: 20),
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.primaryGreen,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$unreadCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
