// File konfigurasi Firebase untuk proyek produksi jadwal-ruangan-bkn.
// Dihasilkan melalui FlutterFire CLI (Web & Android).
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static const String projectId = 'jadwal-ruangan-bkn';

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
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        return web;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions tidak dikonfigurasi untuk platform ini.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyB3KfWWy1iOwLLynLKofJNfiIaeJjJJAKs',
    appId: '1:95217888299:web:56bcead4dddf3f52f88e6e',
    messagingSenderId: '95217888299',
    projectId: 'jadwal-ruangan-bkn',
    authDomain: 'jadwal-ruangan-bkn.firebaseapp.com',
    storageBucket: 'jadwal-ruangan-bkn.firebasestorage.app',
    measurementId: 'G-QKCXBJ1JLW',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBd7rt5fgmeSo7_7Efxhx1ChxySUhB74rI',
    appId: '1:95217888299:android:4180cbd6f02585edf88e6e',
    messagingSenderId: '95217888299',
    projectId: 'jadwal-ruangan-bkn',
    storageBucket: 'jadwal-ruangan-bkn.firebasestorage.app',
  );
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'demo-api-key-jadwal-ruangan',
    appId: '1:000000000000:ios:demojadwalruangan',
    messagingSenderId: '000000000000',
    projectId: projectId,
    storageBucket: '$projectId.appspot.com',
    iosBundleId: 'id.go.bkn.jadwalRuangan',
  );
}
