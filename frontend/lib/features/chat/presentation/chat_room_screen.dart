import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/user_avatar.dart';
import '../data/chat_repository.dart';
import '../domain/chat_message.dart';
import 'forward_message_screen.dart';
import 'photo_preview_screen.dart';
import 'widgets/message_bubble.dart';
import 'widgets/typing_indicator_bubble.dart';

class ChatRoomScreen extends ConsumerStatefulWidget {
  final String chatId;
  final String otherUserId;
  final String initialTitle;

  const ChatRoomScreen({
    super.key,
    required this.chatId,
    required this.otherUserId,
    required this.initialTitle,
  });

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _picker = ImagePicker();

  bool _hasText = false;
  bool _isSendingImage = false;
  ReplyToMessage? _replyingTo;
  String? _highlightedMessageId;
  Timer? _typingIdleTimer;
  Timer? _highlightTimer;
  DateTime? _lastTypingSentAt;
  bool _isCurrentlyTyping = false;

  late ChatRepository _chatRepo;
  String? _savedCurrentUid;

  @override
  void initState() {
    super.initState();
    _messageController.addListener(_handleTextChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _markAsRead();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _chatRepo = ref.read(chatRepositoryProvider);
    _savedCurrentUid = ref.read(authStateProvider).value?.uid;
  }

  void _handleTextChanged() {
    final trimmed = _messageController.text.trim();
    final has = trimmed.isNotEmpty;
    if (has != _hasText) {
      setState(() => _hasText = has);
    }
    _updateTypingStatus(has);
  }

  void _updateTypingStatus(bool hasText) {
    final currentUser = ref.read(authStateProvider).value;
    if (currentUser == null) return;

    if (!hasText) {
      _typingIdleTimer?.cancel();
      if (_isCurrentlyTyping) {
        _isCurrentlyTyping = false;
        _setTypingSafe(currentUser.uid, false);
      }
      return;
    }

    final now = DateTime.now();
    if (!_isCurrentlyTyping ||
        _lastTypingSentAt == null ||
        now.difference(_lastTypingSentAt!) > const Duration(seconds: 3)) {
      _isCurrentlyTyping = true;
      _lastTypingSentAt = now;
      _setTypingSafe(currentUser.uid, true);
    }

    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      _isCurrentlyTyping = false;
      _setTypingSafe(currentUser.uid, false);
    });
  }

  Future<void> _setTypingSafe(String userId, bool isTyping) async {
    try {
      await _chatRepo.setTyping(widget.chatId, userId, isTyping);
    } catch (_) {
      // Ignore transient typing indicator errors
    }
  }

  Future<void> _markAsRead() async {
    final currentUser = ref.read(authStateProvider).value;
    if (currentUser == null) return;
    try {
      await _chatRepo.markChatAsRead(widget.chatId, currentUser.uid);
    } catch (_) {
      // Ignore read-receipt update errors so chat remains usable
    }
  }

  @override
  void dispose() {
    _typingIdleTimer?.cancel();
    _highlightTimer?.cancel();
    if (_isCurrentlyTyping && _savedCurrentUid != null) {
      _chatRepo.setTyping(widget.chatId, _savedCurrentUid!, false).catchError((_) {});
    }
    _messageController.removeListener(_handleTextChanged);
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final currentUser = ref.read(authStateProvider).value;
    if (currentUser == null) return;

    final reply = _replyingTo;
    _typingIdleTimer?.cancel();
    _isCurrentlyTyping = false;
    _messageController.clear();
    if (_replyingTo != null) {
      setState(() => _replyingTo = null);
    }

    try {
      await ref.read(chatRepositoryProvider).sendMessage(
            chatId: widget.chatId,
            senderId: currentUser.uid,
            receiverId: widget.otherUserId,
            text: text,
            replyTo: reply,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengirim pesan: $e')),
        );
      }
    }
  }

  void _showAttachmentPicker(String recipientName) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.primaryTeal,
                foregroundColor: Colors.white,
                child: Icon(Icons.photo_library_outlined),
              ),
              title: const Text('Pilih dari Galeri'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickAndSendImage(ImageSource.gallery, recipientName);
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.secondaryTeal,
                foregroundColor: Colors.white,
                child: Icon(Icons.camera_alt_outlined),
              ),
              title: const Text('Ambil Foto dari Kamera'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickAndSendImage(ImageSource.camera, recipientName);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendImage(
    ImageSource source,
    String recipientName,
  ) async {
    if (_isSendingImage) return;
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 70,
      );
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      final caption = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => ImageComposerScreen(
            imageBytes: bytes,
            recipientName: recipientName,
            replyTo: _replyingTo,
          ),
        ),
      );
      if (caption == null || !mounted) return;

      final currentUser = ref.read(authStateProvider).value;
      if (currentUser == null) return;

      setState(() => _isSendingImage = true);
      final reply = _replyingTo;
      if (_replyingTo != null) {
        setState(() => _replyingTo = null);
      }

      final base64Image = base64Encode(bytes);
      await ref.read(chatRepositoryProvider).sendMessage(
            chatId: widget.chatId,
            senderId: currentUser.uid,
            receiverId: widget.otherUserId,
            text: caption,
            type: MessageType.image,
            imageBase64: base64Image,
            replyTo: reply,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengirim gambar: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSendingImage = false);
    }
  }

  void _startReply(ChatMessage msg, String otherUserName, String currentUid) {
    if (msg.isDeleted) return;
    setState(() {
      _replyingTo = ReplyToMessage(
        messageId: msg.id,
        senderId: msg.senderId,
        senderName: msg.senderId == currentUid ? 'Anda' : otherUserName,
        text: msg.text,
        type: msg.type,
      );
    });
  }

  void _showMessageActions(
    ChatMessage msg,
    String otherUserName,
    String currentUid,
  ) {
    final isMe = msg.senderId == currentUid;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            if (!msg.isDeleted)
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('Balas'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _startReply(msg, otherUserName, currentUid);
                },
              ),
            if (!msg.isDeleted)
              ListTile(
                leading: const Icon(Icons.forward),
                title: const Text('Teruskan'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final forwarded = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => ForwardMessageScreen(message: msg),
                    ),
                  );
                  if (forwarded == true && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Pesan berhasil diteruskan')),
                    );
                  }
                },
              ),
            if (!msg.isDeleted && msg.text.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Salin Teks'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await Clipboard.setData(ClipboardData(text: msg.text));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Teks disalin')),
                    );
                  }
                },
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text(
                'Hapus Pesan',
                style: TextStyle(color: Colors.red),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _confirmDeleteMessage(msg, isMe, currentUid);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteMessage(
    ChatMessage msg,
    bool isMe,
    String currentUid,
  ) async {
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus pesan?'),
        content: Text(
          isMe && !msg.isDeleted
              ? 'Pilih apakah pesan akan dihapus untuk Anda saja atau untuk semua orang.'
              : 'Pesan ini akan dihapus dari riwayat obrolan Anda.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('me'),
            child: const Text('Hapus untuk saya'),
          ),
          if (isMe && !msg.isDeleted)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('everyone'),
              child: const Text(
                'Hapus untuk semua orang',
                style: TextStyle(color: Colors.red),
              ),
            ),
        ],
      ),
    );

    if (action == null) return;

    try {
      final repo = ref.read(chatRepositoryProvider);
      if (action == 'everyone') {
        await repo.deleteMessageForEveryone(
          chatId: widget.chatId,
          messageId: msg.id,
        );
      } else if (action == 'me') {
        await repo.deleteMessageForMe(
          chatId: widget.chatId,
          messageId: msg.id,
          currentUserId: currentUid,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus pesan: $e')),
        );
      }
    }
  }

  void _scrollToMessage(String targetId, List<ChatMessage> messages) {
    final index = messages.indexWhere((m) => m.id == targetId);
    if (index == -1 || !_scrollController.hasClients) return;
    _scrollController.animateTo(
      index * 64.0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
    _highlightTimer?.cancel();
    setState(() => _highlightedMessageId = targetId);
    _highlightTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _highlightedMessageId = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUser = ref.watch(authStateProvider).value;
    final currentUid = currentUser?.uid ?? '';
    final otherUserAsync = ref.watch(userProfileProvider(widget.otherUserId));
    final chatThreadAsync = ref.watch(chatThreadProvider(widget.chatId));
    final messagesAsync = ref.watch(messagesProvider(widget.chatId));

    final otherUser = otherUserAsync.value;
    final chatThread = chatThreadAsync.value;
    final isOtherTyping =
        chatThread?.isUserTyping(widget.otherUserId) ?? false;

    final title = otherUser?.displayName ?? widget.initialTitle;
    final subtitle = isOtherTyping
        ? 'sedang mengetik...'
        : (otherUser != null
            ? DateFormatter.formatLastSeen(
                otherUser.lastSeen,
                otherUser.isOnline,
              )
            : '');

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkChatBg : AppColors.lightChatBg,
      appBar: AppBar(
        titleSpacing: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: isDark ? Colors.white10 : const Color(0xFFECEEF0),
          ),
        ),
        title: Row(
          children: [
            UserAvatar(
              name: title,
              avatarUrl: otherUser?.avatarUrl,
              radius: 19,
              showOnlineDot: true,
              isOnline: otherUser?.isOnline ?? false,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: isOtherTyping
                            ? FontStyle.italic
                            : FontStyle.normal,
                        color: isOtherTyping
                            ? AppColors.primaryGreen
                            : (isDark
                                ? Colors.white60
                                : AppColors.textSecondaryLight),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Panggilan video',
            icon: const Icon(Icons.videocam_outlined),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Panggilan video akan segera hadir.')),
              );
            },
          ),
          IconButton(
            tooltip: 'Panggilan suara',
            icon: const Icon(Icons.call_outlined),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Panggilan suara akan segera hadir.')),
              );
            },
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: isDark
              ? null
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFE9F0F4),
                    Color(0xFFEFEAE2),
                  ],
                ),
        ),
        child: Column(
          children: [
            if (_isSendingImage) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: messagesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) =>
                    Center(child: Text('Terjadi kesalahan: $err')),
                data: (allMessages) {
                  final messages = allMessages
                      .where((m) => !m.deletedFor.contains(currentUid))
                      .toList();

                  if (messages.isEmpty && !isOtherTyping) {
                    return Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1F2C34)
                              : Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text(
                          'Belum ada pesan. Mulailah percakapan!',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    );
                  }

                  final extraItemCount = isOtherTyping ? 1 : 0;
                  return ListView.builder(
                    controller: _scrollController,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    itemCount: messages.length + extraItemCount,
                    itemBuilder: (context, index) {
                      if (isOtherTyping && index == 0) {
                        return TypingIndicatorBubble(senderName: title);
                      }
                      final msg = messages[index - extraItemCount];
                      final isMe = msg.senderId == currentUid;
                      return MessageBubble(
                        message: msg,
                        isMe: isMe,
                        currentUserId: currentUid,
                        isHighlighted: _highlightedMessageId == msg.id,
                        onReply: () => _startReply(msg, title, currentUid),
                        onLongPress: () =>
                            _showMessageActions(msg, title, currentUid),
                        onTapImage: msg.hasImage
                            ? () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => PhotoViewerScreen(
                                      message: msg,
                                      senderTitle: isMe ? 'Anda' : title,
                                    ),
                                  ),
                                );
                              }
                            : null,
                        onTapReplyQuote: (targetId) =>
                            _scrollToMessage(targetId, messages),
                      );
                    },
                  );
                },
              ),
            ),
            if (_replyingTo != null)
              Container(
                margin: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF202C33) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: const Border(
                    left: BorderSide(color: AppColors.primaryGreen, width: 4),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _replyingTo!.senderName,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryGreen,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _replyingTo!.previewLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() => _replyingTo = null),
                    ),
                  ],
                ),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF202C33) : Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.emoji_emotions_outlined),
                              color: isDark
                                  ? Colors.white60
                                  : AppColors.textSecondaryLight,
                              onPressed: () {},
                            ),
                            Expanded(
                              child: TextField(
                                controller: _messageController,
                                minLines: 1,
                                maxLines: 5,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                decoration: const InputDecoration(
                                  hintText: 'Ketik pesan...',
                                  filled: false,
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 10,
                                    horizontal: 4,
                                  ),
                                ),
                                onSubmitted: (_) => _sendMessage(),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Kirim gambar',
                              icon: const Icon(Icons.attach_file),
                              color: isDark
                                  ? Colors.white60
                                  : AppColors.textSecondaryLight,
                              onPressed: () => _showAttachmentPicker(title),
                            ),
                            IconButton(
                              tooltip: 'Kamera',
                              icon: const Icon(Icons.camera_alt_outlined),
                              color: isDark
                                  ? Colors.white60
                                  : AppColors.textSecondaryLight,
                              onPressed: () =>
                                  _pickAndSendImage(ImageSource.camera, title),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: AppColors.primaryGreen,
                      child: IconButton(
                        icon: Icon(
                          _hasText ? Icons.send : Icons.mic,
                          color: Colors.white,
                        ),
                        onPressed: _hasText ? _sendMessage : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
