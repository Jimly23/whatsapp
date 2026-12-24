import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../domain/chat_message.dart';

class MessageBubble extends StatefulWidget {
  final ChatMessage message;
  final bool isMe;
  final String currentUserId;
  final bool isHighlighted;
  final VoidCallback? onReply;
  final VoidCallback? onLongPress;
  final VoidCallback? onTapImage;
  final void Function(String messageId)? onTapReplyQuote;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.currentUserId,
    this.isHighlighted = false,
    this.onReply,
    this.onLongPress,
    this.onTapImage,
    this.onTapReplyQuote,
  });

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  Uint8List? _decodedBytes;

  @override
  void initState() {
    super.initState();
    _decodeImageIfNeeded();
  }

  @override
  void didUpdateWidget(covariant MessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.imageBase64 != widget.message.imageBase64 ||
        oldWidget.message.isDeleted != widget.message.isDeleted) {
      _decodeImageIfNeeded();
    }
  }

  void _decodeImageIfNeeded() {
    final b64 = widget.message.imageBase64;
    if (!widget.message.isDeleted && b64 != null && b64.isNotEmpty) {
      try {
        _decodedBytes = base64Decode(b64);
      } catch (_) {
        _decodedBytes = null;
      }
    } else {
      _decodedBytes = null;
    }
  }

  Widget _buildStatusIcon() {
    switch (widget.message.status) {
      case MessageStatus.sending:
        return const Icon(
          Icons.access_time,
          size: 14,
          color: AppColors.greyTick,
        );
      case MessageStatus.sent:
        return const Icon(
          Icons.done,
          size: 15,
          color: AppColors.greyTick,
        );
      case MessageStatus.delivered:
        return const Icon(
          Icons.done_all,
          size: 15,
          color: AppColors.greyTick,
        );
      case MessageStatus.read:
        return const Icon(
          Icons.done_all,
          size: 15,
          color: AppColors.readTickBlue,
        );
    }
  }

  Widget _buildTimeAndStatus(bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          DateFormatter.formatTime(widget.message.timestamp),
          style: TextStyle(
            fontSize: 11,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        if (widget.isMe && !widget.message.isDeleted) ...[
          const SizedBox(width: 4),
          _buildStatusIcon(),
        ],
      ],
    );
  }

  Widget _buildReplyQuote(BuildContext context, bool isDark) {
    final reply = widget.message.replyTo!;
    final senderLabel = reply.senderId == widget.currentUserId
        ? 'Anda'
        : (reply.senderName.isNotEmpty ? reply.senderName : 'Kontak');

    return GestureDetector(
      onTap: () => widget.onTapReplyQuote?.call(reply.messageId),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.black.withValues(alpha: 0.25)
              : Colors.black.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border(
            left: BorderSide(
              color: widget.isMe ? AppColors.secondaryTeal : AppColors.accentGreen,
              width: 4,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              senderLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: widget.isMe
                    ? AppColors.secondaryTeal
                    : AppColors.accentGreen,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              reply.previewLabel,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageContent(bool isDark) {
    Widget? img;
    if (_decodedBytes != null) {
      img = Image.memory(
        _decodedBytes!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        width: 240,
        height: 220,
      );
    } else if (widget.message.imageUrl != null &&
        widget.message.imageUrl!.isNotEmpty) {
      img = Image.network(
        widget.message.imageUrl!,
        fit: BoxFit.cover,
        width: 240,
        height: 220,
      );
    }

    if (img == null) return const SizedBox.shrink();

    return GestureDetector(
      onTap: widget.onTapImage,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          children: [
            img,
            if (widget.message.text.isEmpty)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        DateFormatter.formatTime(widget.message.timestamp),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white,
                        ),
                      ),
                      if (widget.isMe) ...[
                        const SizedBox(width: 4),
                        _buildStatusIcon(),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor = widget.isMe
        ? (isDark
            ? AppColors.outgoingBubbleDark
            : AppColors.outgoingBubbleLight)
        : (isDark
            ? AppColors.incomingBubbleDark
            : AppColors.incomingBubbleLight);

    final msg = widget.message;

    final bubble = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      color: widget.isHighlighted
          ? AppColors.accentGreen.withValues(alpha: 0.22)
          : Colors.transparent,
      child: Align(
        alignment: widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: widget.onLongPress,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.78,
            ),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              padding: msg.hasImage
                  ? const EdgeInsets.fromLTRB(6, 6, 6, 6)
                  : const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(widget.isMe ? 16 : 4),
                  topRight: Radius.circular(widget.isMe ? 4 : 16),
                  bottomLeft: const Radius.circular(16),
                  bottomRight: const Radius.circular(16),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: msg.isDeleted
                  ? Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 8,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.block,
                              size: 15,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                widget.isMe
                                    ? 'Anda telah menghapus pesan ini'
                                    : 'Pesan ini telah dihapus',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontStyle: FontStyle.italic,
                                  color:
                                      isDark ? Colors.white60 : Colors.black54,
                                ),
                              ),
                            ),
                          ],
                        ),
                        _buildTimeAndStatus(isDark),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (msg.isForwarded)
                          Padding(
                            padding: EdgeInsets.only(
                              left: msg.hasImage ? 4 : 0,
                              bottom: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.shortcut,
                                  size: 14,
                                  color:
                                      isDark ? Colors.white60 : Colors.black54,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Diteruskan',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontStyle: FontStyle.italic,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (msg.replyTo != null)
                          _buildReplyQuote(context, isDark),
                        if (msg.hasImage) _buildImageContent(isDark),
                        if (msg.text.isNotEmpty || !msg.hasImage)
                          Padding(
                            padding: EdgeInsets.only(
                              top: msg.hasImage ? 6 : 0,
                              left: msg.hasImage ? 4 : 0,
                              right: msg.hasImage ? 4 : 0,
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              crossAxisAlignment: WrapCrossAlignment.end,
                              spacing: 6,
                              children: [
                                if (msg.text.isNotEmpty)
                                  Text(
                                    msg.text,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                _buildTimeAndStatus(isDark),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );

    if (msg.isDeleted || widget.onReply == null) {
      return bubble;
    }

    return Dismissible(
      key: ValueKey('swipe_${msg.id}'),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: 0.2},
      confirmDismiss: (_) async {
        widget.onReply?.call();
        return false;
      },
      background: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 20),
          child: Icon(
            Icons.reply,
            color: isDark ? Colors.white70 : AppColors.primaryTeal,
          ),
        ),
      ),
      child: bubble,
    );
  }
}
