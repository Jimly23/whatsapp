import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/utils/date_formatter.dart';
import '../domain/status_item.dart';
import 'status_viewer_screen.dart';
import 'widgets/status_ring_avatar.dart';

class StatusTab extends ConsumerWidget {
  final String searchQuery;
  final VoidCallback onPickImageStatus;

  const StatusTab({
    super.key,
    required this.searchQuery,
    required this.onPickImageStatus,
  });

  List<UserStatusGroup> _groupByUser(List<StatusItem> items) {
    final map = <String, List<StatusItem>>{};
    for (final item in items) {
      map.putIfAbsent(item.userId, () => []).add(item);
    }
    final groups = map.entries.map((entry) {
      final sorted = List<StatusItem>.from(entry.value)
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      final latest = sorted.last;
      return UserStatusGroup(
        userId: entry.key,
        userName: latest.userName,
        userAvatarUrl: latest.userAvatarUrl,
        items: sorted,
      );
    }).toList()
      ..sort((a, b) => b.latestAt.compareTo(a.latestAt));
    return groups;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(authStateProvider).value;
    final currentUid = currentUser?.uid ?? '';
    final statusesAsync = ref.watch(statusListProvider);

    return statusesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Gagal memuat status: $err')),
      data: (statuses) {
        final myStatuses =
            statuses.where((s) => s.userId == currentUid).toList();
        final otherStatuses =
            statuses.where((s) => s.userId != currentUid).toList();

        final allOtherGroups = _groupByUser(otherStatuses).where((g) {
          if (searchQuery.isEmpty) return true;
          return g.userName.toLowerCase().contains(searchQuery);
        }).toList();

        final unviewedGroups =
            allOtherGroups.where((g) => g.hasUnviewed(currentUid)).toList();
        final viewedGroups =
            allOtherGroups.where((g) => !g.hasUnviewed(currentUid)).toList();

        return ListView(
          padding: const EdgeInsets.only(bottom: 110),
          children: [
            ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: StatusRingAvatar(
                name: currentUser?.displayName ?? 'Saya',
                avatarUrl: currentUser?.avatarUrl,
                items: myStatuses,
                currentUserId: currentUid,
                showAddBadge: myStatuses.isEmpty,
              ),
              title: const Text(
                'Status Saya',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
              ),
              subtitle: Text(
                myStatuses.isEmpty
                    ? 'Ketuk untuk menambahkan pembaruan status'
                    : '${myStatuses.length} status • ${DateFormatter.formatStatusTime(myStatuses.last.createdAt)}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5),
              ),
              onTap: () {
                if (myStatuses.isEmpty) {
                  onPickImageStatus();
                } else {
                  final myGroup = UserStatusGroup(
                    userId: currentUid,
                    userName: currentUser?.displayName ?? 'Status Saya',
                    userAvatarUrl: currentUser?.avatarUrl,
                    items: myStatuses,
                  );
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StatusViewerScreen(
                        groups: [myGroup],
                        initialGroupIndex: 0,
                        currentUserId: currentUid,
                      ),
                    ),
                  );
                }
              },
            ),
            if (unviewedGroups.isNotEmpty) ...[
              _SectionHeader(title: 'Pembaruan terkini'),
              for (var i = 0; i < unviewedGroups.length; i++)
                _StatusGroupTile(
                  group: unviewedGroups[i],
                  currentUserId: currentUid,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => StatusViewerScreen(
                          groups: unviewedGroups,
                          initialGroupIndex: i,
                          currentUserId: currentUid,
                        ),
                      ),
                    );
                  },
                ),
            ],
            if (viewedGroups.isNotEmpty) ...[
              _SectionHeader(title: 'Pembaruan yang telah dilihat'),
              for (var i = 0; i < viewedGroups.length; i++)
                _StatusGroupTile(
                  group: viewedGroups[i],
                  currentUserId: currentUid,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => StatusViewerScreen(
                          groups: viewedGroups,
                          initialGroupIndex: i,
                          currentUserId: currentUid,
                        ),
                      ),
                    );
                  },
                ),
            ],
            if (unviewedGroups.isEmpty && viewedGroups.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text(
                    'Belum ada pembaruan status dari kontak.',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.grey.shade600,
        ),
      ),
    );
  }
}

class _StatusGroupTile extends StatelessWidget {
  final UserStatusGroup group;
  final String currentUserId;
  final VoidCallback onTap;

  const _StatusGroupTile({
    required this.group,
    required this.currentUserId,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: StatusRingAvatar(
        name: group.userName,
        avatarUrl: group.userAvatarUrl,
        items: group.items,
        currentUserId: currentUserId,
      ),
      title: Text(
        group.userName,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
      ),
      subtitle: Text(
        DateFormatter.formatStatusTime(group.latestAt),
        style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5),
      ),
      onTap: onTap,
    );
  }
}
