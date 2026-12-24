import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_formatter.dart';
import '../domain/chat_message.dart';

class PhotoViewerScreen extends StatelessWidget {
  final ChatMessage message;
  final String senderTitle;

  const PhotoViewerScreen({
    super.key,
    required this.message,
    required this.senderTitle,
  });

  @override
  Widget build(BuildContext context) {
    Widget imageWidget;
    if (message.imageBase64 != null && message.imageBase64!.isNotEmpty) {
      final bytes = base64Decode(message.imageBase64!);
      imageWidget = Image.memory(bytes, fit: BoxFit.contain);
    } else if (message.imageUrl != null && message.imageUrl!.isNotEmpty) {
      imageWidget = Image.network(message.imageUrl!, fit: BoxFit.contain);
    } else {
      imageWidget = const Icon(
        Icons.broken_image_outlined,
        color: Colors.white54,
        size: 64,
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.75),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              senderTitle,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Text(
              DateFormatter.formatStatusTime(message.timestamp),
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: imageWidget,
            ),
          ),
          if (message.text.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                color: Colors.black.withValues(alpha: 0.6),
                child: SafeArea(
                  top: false,
                  child: Text(
                    message.text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ImageComposerScreen extends StatefulWidget {
  final Uint8List imageBytes;
  final String recipientName;
  final ReplyToMessage? replyTo;

  const ImageComposerScreen({
    super.key,
    required this.imageBytes,
    required this.recipientName,
    this.replyTo,
  });

  @override
  State<ImageComposerScreen> createState() => _ImageComposerScreenState();
}

class _ImageComposerScreenState extends State<ImageComposerScreen> {
  final _captionController = TextEditingController();

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          'Kirim ke ${widget.recipientName}',
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: InteractiveViewer(
                child: Image.memory(
                  widget.imageBytes,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          if (widget.replyTo != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1F2C34),
                borderRadius: BorderRadius.circular(10),
                border: const Border(
                  left: BorderSide(color: AppColors.accentGreen, width: 4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.replyTo!.senderName,
                    style: const TextStyle(
                      color: AppColors.accentGreen,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    widget.replyTo!.previewLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1F2C34),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: TextField(
                        controller: _captionController,
                        style: const TextStyle(color: Colors.white),
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Tambah keterangan...',
                          hintStyle: TextStyle(color: Colors.white60),
                          filled: false,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FloatingActionButton(
                    mini: false,
                    backgroundColor: AppColors.accentGreen,
                    foregroundColor: Colors.white,
                    onPressed: () {
                      Navigator.of(context).pop(_captionController.text.trim());
                    },
                    child: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
