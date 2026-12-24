import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/user_avatar.dart';
import '../domain/status_item.dart';

class StatusViewerScreen extends ConsumerStatefulWidget {
  final List<UserStatusGroup> groups;
  final int initialGroupIndex;
  final String currentUserId;

  const StatusViewerScreen({
    super.key,
    required this.groups,
    required this.initialGroupIndex,
    required this.currentUserId,
  });

  @override
  ConsumerState<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends ConsumerState<StatusViewerScreen>
    with SingleTickerProviderStateMixin {
  late int _groupIndex;
  late int _itemIndex;
  late AnimationController _progressController;
  Uint8List? _cachedImageBytes;
  String? _cachedItemId;

  @override
  void initState() {
    super.initState();
    _groupIndex = widget.initialGroupIndex;
    final group = widget.groups[_groupIndex];
    final firstUnviewed = group.items.indexWhere(
      (item) => !item.isViewedBy(widget.currentUserId),
    );
    _itemIndex = firstUnviewed == -1 ? 0 : firstUnviewed;

    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _nextItem();
        }
      });

    _loadCurrentItem();
  }

  StatusItem get _currentItem => widget.groups[_groupIndex].items[_itemIndex];

  void _loadCurrentItem() {
    final item = _currentItem;
    if (_cachedItemId != item.id) {
      _cachedItemId = item.id;
      if (item.type == StatusType.image &&
          item.imageBase64 != null &&
          item.imageBase64!.isNotEmpty) {
        try {
          _cachedImageBytes = base64Decode(item.imageBase64!);
        } catch (_) {
          _cachedImageBytes = null;
        }
      } else {
        _cachedImageBytes = null;
      }
    }

    if (item.userId != widget.currentUserId &&
        !item.isViewedBy(widget.currentUserId)) {
      ref
          .read(statusRepositoryProvider)
          .markAsViewed(item.id, widget.currentUserId);
    }

    _progressController
      ..reset()
      ..forward();
  }

  void _nextItem() {
    final currentGroup = widget.groups[_groupIndex];
    if (_itemIndex + 1 < currentGroup.items.length) {
      setState(() => _itemIndex++);
      _loadCurrentItem();
    } else if (_groupIndex + 1 < widget.groups.length) {
      setState(() {
        _groupIndex++;
        _itemIndex = 0;
      });
      _loadCurrentItem();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _prevItem() {
    if (_itemIndex > 0) {
      setState(() => _itemIndex--);
      _loadCurrentItem();
    } else if (_groupIndex > 0) {
      setState(() {
        _groupIndex--;
        _itemIndex = widget.groups[_groupIndex].items.length - 1;
      });
      _loadCurrentItem();
    } else {
      _progressController
        ..reset()
        ..forward();
    }
  }

  Future<void> _deleteCurrentStatus() async {
    _progressController.stop();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus status?'),
        content: const Text('Status ini akan dihapus secara permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) {
      if (mounted) _progressController.forward();
      return;
    }

    await ref.read(statusRepositoryProvider).deleteStatus(_currentItem.id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.groups[_groupIndex];
    final item = _currentItem;
    final isMine = item.userId == widget.currentUserId;
    final bgColor = item.type == StatusType.text
        ? Color(item.backgroundColor)
        : Colors.black;

    return Scaffold(
      backgroundColor: bgColor,
      body: GestureDetector(
        onLongPressStart: (_) => _progressController.stop(),
        onLongPressEnd: (_) => _progressController.forward(),
        onTapUp: (details) {
          final width = MediaQuery.of(context).size.width;
          if (details.globalPosition.dx < width * 0.3) {
            _prevItem();
          } else {
            _nextItem();
          }
        },
        child: SafeArea(
          child: Stack(
            children: [
              // Main content
              if (item.type == StatusType.text)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Text(
                      item.text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
              else
                Center(
                  child: _cachedImageBytes != null
                      ? Image.memory(
                          _cachedImageBytes!,
                          fit: BoxFit.contain,
                        )
                      : (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                          ? Image.network(
                              item.imageUrl!,
                              fit: BoxFit.contain,
                            )
                          : const Icon(
                              Icons.broken_image_outlined,
                              color: Colors.white54,
                              size: 64,
                            ),
                ),

              // Top progress bars + header
              Positioned(
                top: 8,
                left: 12,
                right: 12,
                child: Column(
                  children: [
                    AnimatedBuilder(
                      animation: _progressController,
                      builder: (context, _) {
                        return Row(
                          children: List.generate(group.items.length, (i) {
                            double value;
                            if (i < _itemIndex) {
                              value = 1.0;
                            } else if (i == _itemIndex) {
                              value = _progressController.value;
                            } else {
                              value = 0.0;
                            }
                            return Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 2),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    value: value,
                                    minHeight: 3,
                                    backgroundColor: Colors.white30,
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                      Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.arrow_back,
                            color: Colors.white,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        UserAvatar(
                          name: group.userName,
                          avatarUrl: group.userAvatarUrl,
                          radius: 19,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isMine ? 'Status Saya' : group.userName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                DateFormatter.formatStatusTime(item.createdAt),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isMine)
                          IconButton(
                            tooltip: 'Hapus status',
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.white,
                            ),
                            onPressed: _deleteCurrentStatus,
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // Bottom caption or viewer count
              if (item.type == StatusType.image && item.text.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: isMine ? 44 : 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    color: Colors.black.withValues(alpha: 0.55),
                    child: Text(
                      item.text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                    ),
                  ),
                ),

              if (isMine)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.visibility_outlined,
                        color: Colors.white70,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${item.viewedBy.length} dilihat',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
