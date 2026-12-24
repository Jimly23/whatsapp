import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/providers/app_providers.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/auth_screen.dart';
import 'features/chat/presentation/chat_list_screen.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseReady = false;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseReady = true;
  } catch (_) {
    firebaseReady = false;
  }

  runApp(
    ProviderScope(
      overrides: [
        isFirebaseConfiguredProvider.overrideWithValue(firebaseReady),
      ],
      child: const WhatsAppCloneApp(),
    ),
  );
}

class WhatsAppCloneApp extends ConsumerStatefulWidget {
  const WhatsAppCloneApp({super.key});

  @override
  ConsumerState<WhatsAppCloneApp> createState() => _WhatsAppCloneAppState();
}

class _WhatsAppCloneAppState extends ConsumerState<WhatsAppCloneApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    final authRepo = ref.read(authRepositoryProvider);
    if (state == AppLifecycleState.resumed) {
      authRepo.updateOnlineStatus(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      authRepo.updateOnlineStatus(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authAsync = ref.watch(authStateProvider);

    return MaterialApp(
      title: 'WhatsApp Clone',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      home: authAsync.when(
        loading: () => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => Scaffold(
          body: Center(child: Text('Error inisialisasi: $err')),
        ),
        data: (user) {
          if (user == null) {
            return const AuthScreen();
          }
          return const ChatListScreen();
        },
      ),
    );
  }
}
