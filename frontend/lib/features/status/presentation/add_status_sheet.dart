import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/theme/app_theme.dart';
import 'create_image_status_screen.dart';
import 'create_text_status_screen.dart';

Future<void> showAddStatusSheet(
  BuildContext context, {
  required Future<void> Function(ImageSource source) onPickImage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AddStatusSheet(onPickImage: onPickImage),
  );
}

class _AddStatusSheet extends StatelessWidget {
  final Future<void> Function(ImageSource source) onPickImage;

  const _AddStatusSheet({required this.onPickImage});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF111B21) : Colors.white;
    final cardColor = isDark ? const Color(0xFF202C33) : const Color(0xFFF3F5F7);
    final textColor = isDark ? Colors.white : AppColors.textPrimaryLight;

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Stack(
            children: [
              Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : const Color(0xFFD1D5DB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 16, 12),
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(Icons.close, color: textColor),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        Expanded(
                          child: Text(
                            'Tambah status',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _QuickActionButton(
                          icon: Icons.edit_outlined,
                          label: 'Teks',
                          circleColor: cardColor,
                          textColor: textColor,
                          onTap: () {
                            Navigator.of(context).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const CreateTextStatusScreen(),
                              ),
                            );
                          },
                        ),
                        _QuickActionButton(
                          icon: Icons.photo_library_outlined,
                          label: 'Galeri',
                          circleColor: cardColor,
                          textColor: textColor,
                          onTap: () {
                            Navigator.of(context).pop();
                            onPickImage(ImageSource.gallery);
                          },
                        ),
                        _QuickActionButton(
                          icon: Icons.camera_alt_outlined,
                          label: 'Kamera',
                          circleColor: cardColor,
                          textColor: textColor,
                          onTap: () {
                            Navigator.of(context).pop();
                            onPickImage(ImageSource.camera);
                          },
                        ),
                        _QuickActionButton(
                          icon: Icons.mic_none_outlined,
                          label: 'Suara',
                          circleColor: cardColor,
                          textColor: textColor,
                          onTap: () {
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Status suara akan segera hadir.'),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Text(
                          'Terbaru',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_drop_down,
                          color: textColor,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: GridView.count(
                      controller: scrollController,
                      crossAxisCount: 3,
                      crossAxisSpacing: 4,
                      mainAxisSpacing: 4,
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 88),
                      children: [
                        _GridActionTile(
                          backgroundColor: isDark
                              ? const Color(0xFF1A262D)
                              : const Color(0xFFF8F9FA),
                          icon: Icons.camera_alt_outlined,
                          iconColor: AppColors.primaryGreen,
                          label: 'Kamera',
                          textColor: textColor,
                          onTap: () {
                            Navigator.of(context).pop();
                            onPickImage(ImageSource.camera);
                          },
                        ),
                        _GridActionTile(
                          backgroundColor: isDark
                              ? const Color(0xFF1A262D)
                              : const Color(0xFFF0FDF4),
                          icon: Icons.add_photo_alternate_outlined,
                          iconColor: AppColors.primaryGreen,
                          label: 'Pilih Foto',
                          textColor: textColor,
                          onTap: () {
                            Navigator.of(context).pop();
                            onPickImage(ImageSource.gallery);
                          },
                        ),
                        _GridActionTile(
                          backgroundColor: const Color(0xFF075E54),
                          icon: Icons.text_fields_rounded,
                          iconColor: Colors.white,
                          label: 'Status Teks',
                          textColor: Colors.white,
                          onTap: () {
                            Navigator.of(context).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const CreateTextStatusScreen(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Positioned(
                right: 16,
                bottom: 16,
                child: SafeArea(
                  top: false,
                  child: Material(
                    elevation: 3,
                    color: isDark ? const Color(0xFF202C33) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.of(context).pop();
                        onPickImage(ImageSource.gallery);
                      },
                      child: SizedBox(
                        width: 54,
                        height: 54,
                        child: Icon(
                          Icons.folder_copy_outlined,
                          color: textColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color circleColor;
  final Color textColor;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.circleColor,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: circleColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: textColor, size: 24),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _GridActionTile extends StatelessWidget {
  final Color backgroundColor;
  final IconData icon;
  final Color iconColor;
  final String label;
  final Color textColor;
  final VoidCallback onTap;

  const _GridActionTile({
    required this.backgroundColor,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: iconColor, size: 30),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> pickAndOpenImageStatus(
  BuildContext context,
  ImagePicker picker,
  ImageSource source,
) async {
  try {
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 70,
    );
    if (picked == null || !context.mounted) return;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreateImageStatusScreen(imageBytes: bytes),
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memilih gambar: $e')),
      );
    }
  }
}
