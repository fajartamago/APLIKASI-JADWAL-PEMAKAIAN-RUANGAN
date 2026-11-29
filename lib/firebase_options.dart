// Konfigurasi awal untuk mode Firebase Emulator lokal (demo-jadwal-ruangan).
// Untuk menghubungkan ke proyek Firebase produksi Anda, jalankan:
//   firebase login
//   dart pub global activate flutterfire_cli
//   flutterfire configure
// File ini akan otomatis digantikan oleh FlutterFire CLI dengan kredensial
// proyek Firebase Anda.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static const String projectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'demo-jadwal-ruangan',
  );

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
    apiKey: 'demo-api-key-jadwal-ruangan',
    appId: '1:000000000000:web:demojadwalruangan',
    messagingSenderId: '000000000000',
    projectId: projectId,
    authDomain: '$projectId.firebaseapp.com',
    storageBucket: '$projectId.appspot.com',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'demo-api-key-jadwal-ruangan',
    appId: '1:000000000000:android:demojadwalruangan',
    messagingSenderId: '000000000000',
    projectId: projectId,
    storageBucket: '$projectId.appspot.com',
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
