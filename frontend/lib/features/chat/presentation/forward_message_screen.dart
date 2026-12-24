import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/user_avatar.dart';
import '../domain/chat_message.dart';

class ForwardMessageScreen extends ConsumerStatefulWidget {
  final ChatMessage message;

  const ForwardMessageScreen({
    super.key,
    required this.message,
  });

  @override
  ConsumerState<ForwardMessageScreen> createState() =>
      _ForwardMessageScreenState();
}

class _ForwardMessageScreenState extends ConsumerState<ForwardMessageScreen> {
  final Set<String> _selectedUserIds = {};
  String _query = '';
  bool _isSending = false;

  Future<void> _forward() async {
    final currentUser = ref.read(authStateProvider).value;
    if (currentUser == null || _selectedUserIds.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    try {
      final repo = ref.read(chatRepositoryProvider);
      for (final targetUserId in _selectedUserIds) {
        final chatId = await repo.getOrCreatePrivateChat(
          currentUser.uid,
          targetUserId,
        );
        await repo.sendMessage(
          chatId: chatId,
          senderId: currentUser.uid,
          receiverId: targetUserId,
          text: widget.message.text,
          type: widget.message.type,
          imageBase64: widget.message.imageBase64,
          imageUrl: widget.message.imageUrl,
          isForwarded: true,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal meneruskan pesan: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contactsAsync = ref.watch(contactsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Teruskan ke...', style: TextStyle(fontSize: 17)),
            if (_selectedUserIds.isNotEmpty)
              Text(
                '${_selectedUserIds.length} dipilih',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Cari kontak...',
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
                    child: Text('Tidak ada kontak ditemukan.'),
                  );
                }

                return ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final user = filtered[index];
                    final selected = _selectedUserIds.contains(user.uid);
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
                      trailing: Checkbox(
                        value: selected,
                        activeColor: AppColors.primaryTeal,
                        onChanged: (_) {
                          setState(() {
                            if (selected) {
                              _selectedUserIds.remove(user.uid);
                            } else {
                              _selectedUserIds.add(user.uid);
                            }
                          });
                        },
                      ),
                      onTap: () {
                        setState(() {
                          if (selected) {
                            _selectedUserIds.remove(user.uid);
                          } else {
                            _selectedUserIds.add(user.uid);
                          }
                        });
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: _selectedUserIds.isEmpty
          ? null
          : FloatingActionButton(
              onPressed: _isSending ? null : _forward,
              child: _isSending
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send),
            ),
    );
  }
}
