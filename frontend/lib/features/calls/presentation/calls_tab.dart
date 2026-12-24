import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/domain/app_user.dart';

enum CallDirection { incoming, outgoing, missed }

class CallLogEntry {
  final String id;
  final AppUser contact;
  final CallDirection direction;
  final bool isVideo;
  final DateTime timestamp;

  const CallLogEntry({
    required this.id,
    required this.contact,
    required this.direction,
    required this.isVideo,
    required this.timestamp,
  });
}

class CallsTab extends ConsumerStatefulWidget {
  final String searchQuery;

  const CallsTab({
    super.key,
    required this.searchQuery,
  });

  @override
  ConsumerState<CallsTab> createState() => _CallsTabState();
}

class _CallsTabState extends ConsumerState<CallsTab> {
  final List<CallLogEntry> _customLogs = [];
  bool _seededFromContacts = false;

  void _seedLogsIfNeeded(List<AppUser> users) {
    if (_seededFromContacts || users.isEmpty) return;
    _seededFromContacts = true;
    final now = DateTime.now();
    for (var i = 0; i < users.length && i < 3; i++) {
      _customLogs.add(
        CallLogEntry(
          id: 'seed_$i',
          contact: users[i],
          direction: i == 1
              ? CallDirection.missed
              : (i == 0 ? CallDirection.incoming : CallDirection.outgoing),
          isVideo: i == 2,
          timestamp: now.subtract(Duration(minutes: (i + 1) * 38)),
        ),
      );
    }
  }

  void _startCall(AppUser contact, {required bool isVideo}) {
    setState(() {
      _customLogs.insert(
        0,
        CallLogEntry(
          id: 'call_${DateTime.now().millisecondsSinceEpoch}',
          contact: contact,
          direction: CallDirection.outgoing,
          isVideo: isVideo,
          timestamp: DateTime.now(),
        ),
      );
    });

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _ActiveCallDialog(
        contact: contact,
        isVideo: isVideo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final contactsAsync = ref.watch(contactsProvider);

    return contactsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Gagal memuat panggilan: $err')),
      data: (users) {
        _seedLogsIfNeeded(users);

        final filtered = _customLogs.where((entry) {
          if (widget.searchQuery.isEmpty) return true;
          return entry.contact.displayName
                  .toLowerCase()
                  .contains(widget.searchQuery) ||
              entry.contact.phoneNumber
                  .toLowerCase()
                  .contains(widget.searchQuery);
        }).toList();

        return ListView(
          padding: const EdgeInsets.only(bottom: 100),
          children: [
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: AppColors.primaryGreen,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.link, color: Colors.white),
              ),
              title: const Text(
                'Buat tautan panggilan',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5),
              ),
              subtitle: Text(
                'Bagikan tautan untuk panggilan YouChat',
                style: TextStyle(
                  color: isDark ? Colors.white60 : AppColors.textSecondaryLight,
                  fontSize: 13,
                ),
              ),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Tautan panggilan YouChat disalin'),
                  ),
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Text(
                'Terbaru',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white70 : AppColors.textPrimaryLight,
                ),
              ),
            ),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
                child: Column(
                  children: [
                    Icon(
                      Icons.call_outlined,
                      size: 56,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Belum ada riwayat panggilan',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tekan tombol panggilan di kanan bawah untuk memulai.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark
                            ? Colors.white54
                            : AppColors.textSecondaryLight,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final entry in filtered)
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  leading: UserAvatar(
                    name: entry.contact.displayName,
                    avatarUrl: entry.contact.avatarUrl,
                    radius: 24,
                    showOnlineDot: true,
                    isOnline: entry.contact.isOnline,
                  ),
                  title: Text(
                    entry.contact.displayName,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15.5,
                      color: entry.direction == CallDirection.missed
                          ? Colors.redAccent
                          : null,
                    ),
                  ),
                  subtitle: Row(
                    children: [
                      Icon(
                        entry.direction == CallDirection.outgoing
                            ? Icons.call_made
                            : Icons.call_received,
                        size: 15,
                        color: entry.direction == CallDirection.missed
                            ? Colors.redAccent
                            : AppColors.primaryGreen,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        DateFormatter.formatChatListDate(entry.timestamp),
                        style: TextStyle(
                          color: isDark
                              ? Colors.white60
                              : AppColors.textSecondaryLight,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  trailing: IconButton(
                    icon: Icon(
                      entry.isVideo ? Icons.videocam_outlined : Icons.call_outlined,
                      color: AppColors.primaryGreen,
                    ),
                    onPressed: () =>
                        _startCall(entry.contact, isVideo: entry.isVideo),
                  ),
                  onTap: () =>
                      _startCall(entry.contact, isVideo: entry.isVideo),
                ),
          ],
        );
      },
    );
  }
}

void showNewCallPicker(BuildContext context, WidgetRef ref) {
  final contacts = ref.read(contactsProvider).value ?? const <AppUser>[];
  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          const Text(
            'Mulai Panggilan Baru',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (contacts.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Belum ada kontak tersedia.'),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: contacts.length,
                itemBuilder: (_, index) {
                  final user = contacts[index];
                  return ListTile(
                    leading: UserAvatar(
                      name: user.displayName,
                      avatarUrl: user.avatarUrl,
                      radius: 22,
                    ),
                    title: Text(user.displayName),
                    subtitle: Text(user.phoneNumber),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.call_outlined,
                            color: AppColors.primaryGreen,
                          ),
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            showDialog<void>(
                              context: context,
                              barrierDismissible: false,
                              builder: (_) => _ActiveCallDialog(
                                contact: user,
                                isVideo: false,
                              ),
                            );
                          },
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.videocam_outlined,
                            color: AppColors.primaryGreen,
                          ),
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            showDialog<void>(
                              context: context,
                              barrierDismissible: false,
                              builder: (_) => _ActiveCallDialog(
                                contact: user,
                                isVideo: true,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    ),
  );
}

class _ActiveCallDialog extends StatefulWidget {
  final AppUser contact;
  final bool isVideo;

  const _ActiveCallDialog({
    required this.contact,
    required this.isVideo,
  });

  @override
  State<_ActiveCallDialog> createState() => _ActiveCallDialogState();
}

class _ActiveCallDialogState extends State<_ActiveCallDialog> {
  bool _muted = false;
  bool _speaker = false;

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: const Color(0xFF0B141A),
      child: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Column(
                children: [
                  Text(
                    widget.isVideo ? 'Panggilan Video YouChat' : 'Panggilan Suara YouChat',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  UserAvatar(
                    name: widget.contact.displayName,
                    avatarUrl: widget.contact.avatarUrl,
                    radius: 52,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.contact.displayName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Memanggil...',
                    style: TextStyle(color: Colors.white60, fontSize: 15),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 42),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor:
                          _speaker ? Colors.white : Colors.white12,
                      foregroundColor:
                          _speaker ? Colors.black : Colors.white,
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: const Icon(Icons.volume_up_outlined),
                    onPressed: () => setState(() => _speaker = !_speaker),
                  ),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor:
                          _muted ? Colors.white : Colors.white12,
                      foregroundColor: _muted ? Colors.black : Colors.white,
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: Icon(_muted ? Icons.mic_off : Icons.mic_none),
                    onPressed: () => setState(() => _muted = !_muted),
                  ),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.all(18),
                    ),
                    icon: const Icon(Icons.call_end),
                    onPressed: () => Navigator.of(context).pop(),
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
