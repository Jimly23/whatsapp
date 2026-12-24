import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../domain/app_user.dart';

abstract class AuthRepository {
  Stream<AppUser?> authStateChanges();
  Future<AppUser?> getCurrentUser();
  Future<AppUser> signInWithEmail(String email, String password);
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    required String displayName,
  });
  Future<void> updateOnlineStatus(bool isOnline);
  Future<void> updateProfile({String? displayName, String? about});
  Future<void> signOut();
}

class FirebaseAuthRepository implements AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  @override
  Stream<AppUser?> authStateChanges() {
    return _auth.authStateChanges().asyncMap((firebaseUser) async {
      if (firebaseUser == null) return null;
      final doc = await _firestore.collection('users').doc(firebaseUser.uid).get();
      if (doc.exists && doc.data() != null) {
        return AppUser.fromMap(doc.data()!, firebaseUser.uid);
      }
      return AppUser(
        uid: firebaseUser.uid,
        email: firebaseUser.email ?? '',
        displayName: firebaseUser.displayName ?? 'User',
      );
    });
  }

  @override
  Future<AppUser?> getCurrentUser() async {
    final firebaseUser = _auth.currentUser;
    if (firebaseUser == null) return null;
    final doc = await _firestore.collection('users').doc(firebaseUser.uid).get();
    if (doc.exists && doc.data() != null) {
      return AppUser.fromMap(doc.data()!, firebaseUser.uid);
    }
    return AppUser(
      uid: firebaseUser.uid,
      email: firebaseUser.email ?? '',
      displayName: firebaseUser.displayName ?? 'User',
    );
  }

  @override
  Future<AppUser> signInWithEmail(String email, String password) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user!;
    await _firestore.collection('users').doc(user.uid).set({
      'isOnline': true,
      'lastSeen': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    final doc = await _firestore.collection('users').doc(user.uid).get();
    return AppUser.fromMap(doc.data() ?? {}, user.uid);
  }

  @override
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user!;
    await user.updateDisplayName(displayName.trim());

    final appUser = AppUser(
      uid: user.uid,
      email: email.trim(),
      displayName: displayName.trim(),
      isOnline: true,
      lastSeen: DateTime.now(),
    );

    await _firestore.collection('users').doc(user.uid).set(appUser.toMap());
    return appUser;
  }

  @override
  Future<void> updateOnlineStatus(bool isOnline) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _firestore.collection('users').doc(user.uid).set({
      'isOnline': isOnline,
      'lastSeen': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> updateProfile({String? displayName, String? about}) async {
    final user = _auth.currentUser;
    if (user == null) return;
    final updates = <String, dynamic>{};
    if (displayName != null && displayName.trim().isNotEmpty) {
      updates['displayName'] = displayName.trim();
      await user.updateDisplayName(displayName.trim());
    }
    if (about != null) {
      updates['about'] = about.trim();
    }
    if (updates.isNotEmpty) {
      await _firestore.collection('users').doc(user.uid).set(
            updates,
            SetOptions(merge: true),
          );
    }
  }

  @override
  Future<void> signOut() async {
    await updateOnlineStatus(false);
    await _auth.signOut();
  }
}

/// In-memory demo auth repository used when Firebase is not yet configured.
class MockAuthRepository implements AuthRepository {
  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _currentUser;

  static final List<AppUser> demoUsers = [
    AppUser(
      uid: 'demo_me',
      email: 'demo@whatsapp.clone',
      displayName: 'Anda (Demo)',
      about: 'Sedang membangun WhatsApp Clone dengan Flutter',
      isOnline: true,
      lastSeen: DateTime.now(),
    ),
    AppUser(
      uid: 'user_budi',
      email: 'budi@example.com',
      displayName: 'Budi Santoso',
      about: 'Available',
      isOnline: true,
      lastSeen: DateTime.now(),
    ),
    AppUser(
      uid: 'user_siti',
      email: 'siti@example.com',
      displayName: 'Siti Rahma',
      about: 'Sibuk kerja dulu ya',
      isOnline: false,
      lastSeen: DateTime.now().subtract(const Duration(minutes: 25)),
    ),
    AppUser(
      uid: 'user_andi',
      email: 'andi@example.com',
      displayName: 'Andi Wijaya',
      about: 'Flutter Developer',
      isOnline: false,
      lastSeen: DateTime.now().subtract(const Duration(hours: 3)),
    ),
  ];

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _currentUser;
    yield* _controller.stream;
  }

  @override
  Future<AppUser?> getCurrentUser() async => _currentUser;

  @override
  Future<AppUser> signInWithEmail(String email, String password) async {
    await Future.delayed(const Duration(milliseconds: 350));
    if (email.trim().isEmpty || password.length < 6) {
      throw Exception('Email harus valid dan password minimal 6 karakter.');
    }
    _currentUser = demoUsers.first.copyWith(
      displayName: email.split('@').first,
      isOnline: true,
      lastSeen: DateTime.now(),
    );
    _controller.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    await Future.delayed(const Duration(milliseconds: 350));
    if (email.trim().isEmpty || password.length < 6 || displayName.trim().isEmpty) {
      throw Exception('Lengkapi nama, email, dan password (min. 6 karakter).');
    }
    _currentUser = AppUser(
      uid: 'demo_me',
      email: email.trim(),
      displayName: displayName.trim(),
      isOnline: true,
      lastSeen: DateTime.now(),
    );
    _controller.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<void> updateOnlineStatus(bool isOnline) async {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(
        isOnline: isOnline,
        lastSeen: DateTime.now(),
      );
      _controller.add(_currentUser);
    }
  }

  @override
  Future<void> updateProfile({String? displayName, String? about}) async {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(
        displayName: displayName,
        about: about,
      );
      _controller.add(_currentUser);
    }
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }
}
