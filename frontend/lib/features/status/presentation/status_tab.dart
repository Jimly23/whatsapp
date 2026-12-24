import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
        final orderedTrayGroups = [...unviewedGroups, ...viewedGroups];

        final myGroup = myStatuses.isEmpty
            ? null
            : UserStatusGroup(
                userId: currentUid,
                userName: currentUser?.displayName ?? 'Cerita Anda',
                userAvatarUrl: currentUser?.avatarUrl,
                items: myStatuses,
              );

        final feedGroups = <UserStatusGroup>[
          ?myGroup,
          ...orderedTrayGroups,
        ];

        return ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            // Instagram-style Horizontal Story Tray
            SizedBox(
              height: 112,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                children: [
                  _InstagramTrayItem(
                    label: 'Cerita Anda',
                    name: currentUser?.displayName ?? 'Anda',
                    avatarUrl: currentUser?.avatarUrl,
                    items: myStatuses,
                    currentUserId: currentUid,
                    showAddBadge: true,
                    onAddTap: onPickImageStatus,
                    onTap: () {
                      if (myGroup != null) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => StatusViewerScreen(
                              groups: [myGroup],
                              initialGroupIndex: 0,
                              currentUserId: currentUid,
                            ),
                          ),
                        );
                      } else {
                        onPickImageStatus();
                      }
                    },
                  ),
                  for (var i = 0; i < orderedTrayGroups.length; i++)
                    _InstagramTrayItem(
                      label: orderedTrayGroups[i].userName,
                      name: orderedTrayGroups[i].userName,
                      avatarUrl: orderedTrayGroups[i].userAvatarUrl,
                      items: orderedTrayGroups[i].items,
                      currentUserId: currentUid,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => StatusViewerScreen(
                              groups: orderedTrayGroups,
                              initialGroupIndex: i,
                              currentUserId: currentUid,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: 0.7,
              color: isDark ? Colors.white10 : const Color(0xFFECEEF0),
            ),
            if (feedGroups.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 48, 24, 0),
                child: Column(
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 54,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Belum ada cerita',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Bagikan foto atau teks untuk tampil di feed cerita.',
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
              for (var i = 0; i < feedGroups.length; i++)
                _InstagramStoryFeedCard(
                  group: feedGroups[i],
                  isOwn: feedGroups[i].userId == currentUid,
                  currentUserId: currentUid,
                  onTap: () {
                    final targetGroups = feedGroups[i].userId == currentUid
                        ? [feedGroups[i]]
                        : orderedTrayGroups;
                    final initialIndex = feedGroups[i].userId == currentUid
                        ? 0
                        : orderedTrayGroups.indexOf(feedGroups[i]);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => StatusViewerScreen(
                          groups: targetGroups,
                          initialGroupIndex: initialIndex < 0 ? 0 : initialIndex,
                          currentUserId: currentUid,
                        ),
                      ),
                    );
                  },
                ),
          ],
        );
      },
    );
  }
}

class _InstagramTrayItem extends StatelessWidget {
  final String label;
  final String name;
  final String? avatarUrl;
  final List<StatusItem> items;
  final String currentUserId;
  final bool showAddBadge;
  final VoidCallback? onAddTap;
  final VoidCallback onTap;

  const _InstagramTrayItem({
    required this.label,
    required this.name,
    required this.avatarUrl,
    required this.items,
    required this.currentUserId,
    this.showAddBadge = false,
    this.onAddTap,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 82,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusRingAvatar(
              name: name,
              avatarUrl: avatarUrl,
              items: items,
              currentUserId: currentUserId,
              radius: 30,
              showAddBadge: showAddBadge,
              onAddTap: onAddTap,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : AppColors.textPrimaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstagramStoryFeedCard extends StatelessWidget {
  final UserStatusGroup group;
  final bool isOwn;
  final String currentUserId;
  final VoidCallback onTap;

  const _InstagramStoryFeedCard({
    required this.group,
    required this.isOwn,
    required this.currentUserId,
    required this.onTap,
  });

  Widget _buildMediaContent(StatusItem latest) {
    if (latest.type == StatusType.image) {
      if (latest.imageBase64 != null && latest.imageBase64!.isNotEmpty) {
        try {
          return Image.memory(
            base64Decode(latest.imageBase64!),
            fit: BoxFit.cover,
            width: double.infinity,
            height: 300,
          );
        } catch (_) {}
      }
      if (latest.imageUrl != null && latest.imageUrl!.isNotEmpty) {
        return Image.network(
          latest.imageUrl!,
          fit: BoxFit.cover,
          width: double.infinity,
          height: 300,
          errorBuilder: (_, _, _) => Container(
            height: 300,
            color: const Color(0xFF1F2C34),
            alignment: Alignment.center,
            child: const Icon(Icons.broken_image_outlined,
                color: Colors.white54, size: 42),
          ),
        );
      }
    }

    return Container(
      width: double.infinity,
      height: 260,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Color(latest.backgroundColor),
      ),
      alignment: Alignment.center,
      child: Text(
        latest.text,
        maxLines: 6,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          height: 1.35,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final latest = group.items.last;
    final title = isOwn ? 'Status Saya' : group.userName;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Instagram-style Post/Story Header
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
            child: Row(
            children: [
              StatusRingAvatar(
                name: group.userName,
                avatarUrl: group.userAvatarUrl,
                items: group.items,
                currentUserId: currentUserId,
                radius: 17,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    Text(
                      '${group.items.length} status • ${DateFormatter.formatStatusTime(latest.createdAt)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? Colors.white60
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.more_horiz),
                onPressed: onTap,
              ),
            ],
          ),
        ),
        ),
        // Story Media / Text Card
        GestureDetector(
          onTap: onTap,
          child: Stack(
            children: [
              _buildMediaContent(latest),
              if (group.items.length > 1)
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${group.items.length} cerita',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // Instagram-style Action Footer
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(
            children: [
              Icon(
                Icons.remove_red_eye_outlined,
                size: 19,
                color: isDark ? Colors.white70 : AppColors.textSecondaryLight,
              ),
              const SizedBox(width: 6),
              Text(
                '${latest.viewedBy.length} dilihat',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white70 : AppColors.textSecondaryLight,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.play_circle_outline, size: 18),
                label: const Text('Lihat cerita'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 0.7,
          color: isDark ? Colors.white10 : const Color(0xFFECEEF0),
        ),
      ],
    );
  }
}
