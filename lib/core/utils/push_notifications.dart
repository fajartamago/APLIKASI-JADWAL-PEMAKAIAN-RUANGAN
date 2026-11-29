import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repo.dart';

/// Mendaftarkan perangkat ke FCM dan menyimpan token ke `users/{uid}.fcmTokens`.
/// Aman dipanggil pada emulator / platform tanpa FCM: kegagalan ditangani tanpa mengganggu UI.
Future<void> registerPushNotificationsIfSupported({
  required String uid,
  required AuthRepository authRepo,
}) async {
  try {
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;

    messaging.onRegistered.listen((token) {
      if (token.isNotEmpty) {
        authRepo.registerFcmToken(uid, token);
      }
    });

    const vapid = String.fromEnvironment('FCM_VAPID_KEY');
    await messaging.register(
      vapidKey: kIsWeb && vapid.isNotEmpty ? vapid : null,
    );
  } catch (_) {
    // Abaikan di lingkungan emulator / browser tanpa dukungan FCM
  }
}
