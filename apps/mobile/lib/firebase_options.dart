import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Every value comes from --dart-define; see README.md.
abstract final class Env {
  static const gatewayUrl = String.fromEnvironment('GATEWAY_URL', defaultValue: 'http://localhost:8080');
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const appIdAndroid = String.fromEnvironment('FIREBASE_APP_ID_ANDROID');
  static const appIdWeb = String.fromEnvironment('FIREBASE_APP_ID_WEB');
  static const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  static const storageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const vapidKey = String.fromEnvironment('FCM_VAPID_KEY');
  static const recaptchaKey = String.fromEnvironment('RECAPTCHA_KEY');
}

abstract final class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => FirebaseOptions(
    apiKey: Env.apiKey,
    projectId: Env.projectId,
    messagingSenderId: Env.senderId,
    appId: kIsWeb ? Env.appIdWeb : Env.appIdAndroid,
    authDomain: Env.authDomain.isEmpty ? null : Env.authDomain,
    storageBucket: Env.storageBucket.isEmpty ? null : Env.storageBucket,
  );
}
