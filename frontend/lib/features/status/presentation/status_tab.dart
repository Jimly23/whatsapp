import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/user_avatar.dart';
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

        final myGroup = myStatuses.isEmpty
            ? null
            : UserStatusGroup(
                userId: currentUid,
                userName: currentUser?.displayName ?? 'Status Saya',
                userAvatarUrl: currentUser?.avatarUrl,
                items: myStatuses,
              );

        return ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Text(
                'Status',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
            ),
            SizedBox(
              height: 162,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _AddStatusCard(
                    userName: currentUser?.displayName ?? 'Saya',
                    avatarUrl: currentUser?.avatarUrl,
                    onTap: onPickImageStatus,
                  ),
                  if (myGroup != null) ...[
                    const SizedBox(width: 10),
                    _StatusPreviewCard(
                      group: myGroup,
                      labelOverride: 'Status Saya',
                      currentUserId: currentUid,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => StatusViewerScreen(
                              groups: [myGroup],
                              initialGroupIndex: 0,
                              currentUserId: currentUid,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  for (var i = 0; i < allOtherGroups.length; i++) ...[
                    const SizedBox(width: 10),
                    _StatusPreviewCard(
                      group: allOtherGroups[i],
                      currentUserId: currentUid,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => StatusViewerScreen(
                              groups: allOtherGroups,
                              initialGroupIndex: i,
                              currentUserId: currentUid,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (myGroup != null)
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: StatusRingAvatar(
                  name: myGroup.userName,
                  avatarUrl: myGroup.userAvatarUrl,
                  items: myStatuses,
                  currentUserId: currentUid,
                ),
                title: const Text(
                  'Status Saya',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5),
                ),
                subtitle: Text(
                  '${myStatuses.length} status • ${DateFormatter.formatStatusTime(myStatuses.last.createdAt)}',
                  style: TextStyle(
                    color: isDark ? Colors.white60 : AppColors.textSecondaryLight,
                    fontSize: 13,
                  ),
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StatusViewerScreen(
                        groups: [myGroup],
                        initialGroupIndex: 0,
                        currentUserId: currentUid,
                      ),
                    ),
                  );
                },
              ),
            if (unviewedGroups.isNotEmpty) ...[
              const _SectionHeader(title: 'Pembaruan terkini'),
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
              const _SectionHeader(title: 'Pembaruan yang telah dilihat'),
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
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: Text(
                  'Belum ada pembaruan status dari kontak.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDark ? Colors.white54 : AppColors.textSecondaryLight,
                    fontSize: 13.5,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AddStatusCard extends StatelessWidget {
  final String userName;
  final String? avatarUrl;
  final VoidCallback onTap;

  const _AddStatusCard({
    required this.userName,
    required this.avatarUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 98,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1F2C34) : const Color(0xFFF5F6F6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? Colors.white12 : const Color(0xFFE7E9EC),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SizedBox(height: 4),
            Stack(
              clipBehavior: Clip.none,
              children: [
                UserAvatar(
                  name: userName,
                  avatarUrl: avatarUrl,
                  radius: 26,
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF1F2C34)
                            : const Color(0xFFF5F6F6),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.add,
                      size: 15,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              'Tambah\nstatus',
              textAlign: TextAlign.center,
              maxLines: 2,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : AppColors.textPrimaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPreviewCard extends StatelessWidget {
  final UserStatusGroup group;
  final String currentUserId;
  final String? labelOverride;
  final VoidCallback onTap;

  const _StatusPreviewCard({
    required this.group,
    required this.currentUserId,
    this.labelOverride,
    required this.onTap,
  });

  Widget _buildBackground(StatusItem latest) {
    if (latest.type == StatusType.image) {
      if (latest.imageBase64 != null && latest.imageBase64!.isNotEmpty) {
        try {
          return Image.memory(
            base64Decode(latest.imageBase64!),
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          );
        } catch (_) {}
      }
      if (latest.imageUrl != null && latest.imageUrl!.isNotEmpty) {
        return Image.network(
          latest.imageUrl!,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, _, _) => Container(color: const Color(0xFF1F2C34)),
        );
      }
    }

    return Container(
      color: Color(latest.backgroundColor),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 34),
      alignment: Alignment.center,
      child: Text(
        latest.text,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final latest = group.items.last;
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 98,
          height: 162,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildBackground(latest),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.15),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.72),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: StatusRingAvatar(
                  name: group.userName,
                  avatarUrl: group.userAvatarUrl,
                  items: group.items,
                  currentUserId: currentUserId,
                  radius: 18,
                ),
              ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Text(
                  labelOverride ?? group.userName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: isDark ? Colors.white70 : AppColors.textPrimaryLight,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: StatusRingAvatar(
        name: group.userName,
        avatarUrl: group.userAvatarUrl,
        items: group.items,
        currentUserId: currentUserId,
      ),
      title: Text(
        group.userName,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5),
      ),
      subtitle: Text(
        DateFormatter.formatStatusTime(group.latestAt),
        style: TextStyle(
          color: isDark ? Colors.white60 : AppColors.textSecondaryLight,
          fontSize: 13,
        ),
      ),
      onTap: onTap,
    );
  }
}
