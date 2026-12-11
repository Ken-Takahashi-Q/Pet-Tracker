// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return ios;
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for windows - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyB8Kr4bQaW4KiET6sKfdXXHPZhRXZxpY4k',
    appId: '1:837973006192:web:54ec2371b15023f02da1b5',
    messagingSenderId: '837973006192',
    projectId: 'pet-tracker-hb-2026',
    authDomain: 'pet-tracker-hb-2026.firebaseapp.com',
    storageBucket: 'pet-tracker-hb-2026.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyApq-En-oXUr0TDwLWG1PZoq_DNQNRde8Q',
    appId: '1:837973006192:android:8fc8b975e3bcfe592da1b5',
    messagingSenderId: '837973006192',
    projectId: 'pet-tracker-hb-2026',
    storageBucket: 'pet-tracker-hb-2026.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyD7F5_oS9rA9hBYoEhPgQqoyl2UxN3r_Xs',
    appId: '1:837973006192:ios:03bcce8af815f4fd2da1b5',
    messagingSenderId: '837973006192',
    projectId: 'pet-tracker-hb-2026',
    storageBucket: 'pet-tracker-hb-2026.firebasestorage.app',
    iosClientId:
        '837973006192-k6u1djpotmm3ki6f08h9f7avbsrosn7s.apps.googleusercontent.com',
    iosBundleId: 'work.highbridge.pettracker',
  );
}
