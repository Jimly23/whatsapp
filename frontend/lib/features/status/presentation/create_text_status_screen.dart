import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';

class CreateTextStatusScreen extends ConsumerStatefulWidget {
  const CreateTextStatusScreen({super.key});

  @override
  ConsumerState<CreateTextStatusScreen> createState() =>
      _CreateTextStatusScreenState();
}

class _CreateTextStatusScreenState
    extends ConsumerState<CreateTextStatusScreen> {
  static const List<int> _palette = [
    0xFF075E54,
    0xFF512DA8,
    0xFFC2185B,
    0xFF283593,
    0xFFE65100,
    0xFF2E7D32,
    0xFF37474F,
  ];

  final _textController = TextEditingController();
  int _colorIndex = 0;
  bool _isSending = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;
    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    setState(() => _isSending = true);
    try {
      await ref.read(statusRepositoryProvider).createTextStatus(
            user: user,
            text: text,
            backgroundColor: _palette[_colorIndex],
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuat status: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = Color(_palette[_colorIndex]);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Ganti warna latar',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () {
              setState(() {
                _colorIndex = (_colorIndex + 1) % _palette.length;
              });
            },
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: TextField(
            controller: _textController,
            autofocus: true,
            maxLines: null,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w600,
            ),
            cursorColor: Colors.white,
            decoration: const InputDecoration(
              hintText: 'Ketik status...',
              hintStyle: TextStyle(
                color: Colors.white54,
                fontSize: 28,
                fontWeight: FontWeight.w500,
              ),
              filled: false,
              border: InputBorder.none,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
      floatingActionButton: _textController.text.trim().isEmpty
          ? null
          : FloatingActionButton(
              onPressed: _isSending ? null : _submit,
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
