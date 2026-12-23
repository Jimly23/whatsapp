import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whatsapp_clone/core/providers/app_providers.dart';
import 'package:whatsapp_clone/main.dart';

void main() {
  testWidgets('Login in Demo Mode and open chat list', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isFirebaseConfiguredProvider.overrideWithValue(false),
        ],
        child: const WhatsAppCloneApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify AuthScreen is shown
    expect(find.text('Masuk ke WhatsApp Clone'), findsOneWidget);

    // Enter email and password
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'tester@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'password123',
    );

    // Tap Masuk
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    // Verify ChatListScreen is shown with demo chats
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Budi Santoso'), findsOneWidget);
  });
}
