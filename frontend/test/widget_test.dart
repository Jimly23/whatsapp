import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whatsapp_clone/core/providers/app_providers.dart';
import 'package:whatsapp_clone/features/chat/domain/chat_message.dart';
import 'package:whatsapp_clone/features/chat/presentation/photo_preview_screen.dart';
import 'package:whatsapp_clone/main.dart';

// 1x1 PNG transparent pixel for widget tests
const _samplePngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

Future<void> _loginDemo(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        isBackendConfiguredProvider.overrideWithValue(false),
      ],
      child: const WhatsAppCloneApp(),
    ),
  );
  await tester.pumpAndSettle();

  expect(find.text('Masuk ke YouChat'), findsOneWidget);

  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nomor HP'),
    '081234567890',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Password'),
    'password123',
  );

  await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Login in Demo Mode, verify YouChat & 3-tab bottom navbar',
      (tester) async {
    await _loginDemo(tester);

    expect(find.text('YouChat'), findsOneWidget);
    expect(find.text('Budi Santoso'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Pembaruan'), findsOneWidget);
    expect(find.text('Panggilan'), findsOneWidget);

    // Switch to Panggilan tab
    await tester.tap(find.text('Panggilan'));
    await tester.pumpAndSettle();
    expect(find.text('Buat tautan panggilan'), findsOneWidget);
  });

  testWidgets('Typing indicator, reply, forward, and delete in chat room',
      (tester) async {
    await _loginDemo(tester);

    // Open Budi Santoso chat
    await tester.tap(find.text('Budi Santoso'));
    await tester.pumpAndSettle();

    expect(find.text('Halo! Proyek Flutter-nya sudah jalan?'), findsOneWidget);

    // Send a message and verify typing indicator appears before auto-reply finishes
    await tester.enterText(
      find.widgetWithText(TextField, 'Ketik pesan...'),
      'Halo Budi',
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();

    // Advance 500ms -> Demo typing indicator should be active
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('sedang mengetik...'), findsAtLeastNWidgets(1));

    // Advance past 1600ms -> auto-reply finishes and timers complete
    await tester.pump(const Duration(seconds: 2));
    expect(
      find.text('Siap, pesan "Halo Budi" sudah diterima!'),
      findsOneWidget,
    );

    // Long press on our message to open Reply -> reply to it
    await tester.longPress(find.text('Halo Budi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Balas'));
    await tester.pumpAndSettle();

    expect(find.text('Anda'), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextField, 'Ketik pesan...'),
      'Ini balasan',
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('Ini balasan'), findsOneWidget);

    // Forward 'Ini balasan' to Siti Rahma
    await tester.longPress(find.text('Ini balasan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teruskan'));
    await tester.pumpAndSettle();

    expect(find.text('Teruskan ke...'), findsOneWidget);
    await tester.tap(find.text('Siti Rahma'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();

    expect(find.text('Pesan berhasil diteruskan'), findsOneWidget);

    // Delete 'Halo Budi' for everyone
    await tester.longPress(find.text('Halo Budi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus Pesan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus untuk semua orang'));
    await tester.pumpAndSettle();

    expect(find.text('Anda telah menghapus pesan ini'), findsOneWidget);
  });

  testWidgets('Image message renders and opens PhotoViewerScreen preview',
      (tester) async {
    await _loginDemo(tester);

    final element = tester.element(find.text('Budi Santoso'));
    final container = ProviderScope.containerOf(element);
    await container.read(chatRepositoryProvider).sendMessage(
          chatId: 'demo_me_user_budi',
          senderId: 'user_budi',
          receiverId: 'demo_me',
          text: 'Foto test',
          type: MessageType.image,
          imageBase64: _samplePngBase64,
        );

    await tester.tap(find.text('Budi Santoso'));
    await tester.pumpAndSettle();

    expect(find.text('Foto test'), findsOneWidget);

    // Tap the image to open PhotoViewerScreen
    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();

    expect(find.byType(PhotoViewerScreen), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('Status tab allows creating text status and viewing statuses',
      (tester) async {
    await _loginDemo(tester);

    // Switch to Pembaruan (Status) tab
    await tester.tap(find.text('Pembaruan'));
    await tester.pumpAndSettle();

    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Cerita Anda'), findsOneWidget);

    // Create a text status
    await tester.tap(find.byIcon(Icons.edit));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Ketik status...'),
      'Status baru dari test!',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();

    // Verify own status appears in Instagram-style feed card
    expect(find.textContaining('1 status'), findsOneWidget);

    // Open own status viewer
    await tester.tap(find.text('Status Saya').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Status baru dari test!'), findsAtLeastNWidgets(1));

    // Close viewer cleanly
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
  });

  test('Decode sample image bytes helper works', () {
    final bytes = base64Decode(_samplePngBase64);
    expect(bytes.isNotEmpty, isTrue);
  });
}
