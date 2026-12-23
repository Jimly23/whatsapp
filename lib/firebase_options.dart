import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not configured for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBm5RslBb4QU0w4WU6UiF0dJ5mOEn4xfUg',
    appId: '1:675113058461:android:63941f865a45b8e2cf1474',
    messagingSenderId: '675113058461',
    projectId: 'whatsapp-40fad',
    storageBucket: 'whatsapp-40fad.firebasestorage.app',
  );
}
