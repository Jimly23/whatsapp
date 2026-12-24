import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/widgets/user_avatar.dart';
import 'chat_room_screen.dart';

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  String _query = '';
  String? _openingChatUid;

  Future<void> _openChat(String currentUserId, String otherUserId, String displayName) async {
    if (_openingChatUid != null) return;
    setState(() => _openingChatUid = otherUserId);
    try {
      final chatId = await ref
          .read(chatRepositoryProvider)
          .getOrCreatePrivateChat(currentUserId, otherUserId);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ChatRoomScreen(
            chatId: chatId,
            otherUserId: otherUserId,
            initialTitle: displayName,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuka obrolan: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _openingChatUid = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(authStateProvider).value;
    final contactsAsync = ref.watch(contactsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pilih Kontak'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Cari nama atau nomor HP...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (val) => setState(() => _query = val.toLowerCase()),
            ),
          ),
          Expanded(
            child: contactsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (users) {
                final filtered = users.where((u) {
                  return u.displayName.toLowerCase().contains(_query) ||
                      u.phoneNumber.toLowerCase().contains(_query);
                }).toList();

                if (filtered.isEmpty) {
                  return const Center(
                    child: Text('Tidak ada pengguna ditemukan.'),
                  );
                }

                return ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final user = filtered[index];
                    final isOpening = _openingChatUid == user.uid;
                    return ListTile(
                      leading: UserAvatar(
                        name: user.displayName,
                        avatarUrl: user.avatarUrl,
                        showOnlineDot: true,
                        isOnline: user.isOnline,
                      ),
                      title: Text(
                        user.displayName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        user.about,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: isOpening
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : null,
                      onTap: currentUser == null
                          ? null
                          : () => _openChat(
                                currentUser.uid,
                                user.uid,
                                user.displayName,
                              ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
