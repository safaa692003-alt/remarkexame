import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase configuration for Smart Exam Grader.
///
/// Replace the placeholder values below with your Firebase project config
/// (from Firebase Console -> Project Settings -> Your apps -> Web app),
/// or run `flutterfire configure` to auto-generate this file for all platforms.
class DefaultFirebaseOptions {
  static const String _webApiKey = 'AIzaSyDNqWNp4_ZOQYtc09cVSCC4h-OjOeAw8Ug';
  static const String _webAppId = '1:485300292153:web:3dbbccc9d6e7ac8221dbe8';
  static const String _messagingSenderId = '485300292153';
  static const String _projectId = 'remarkexame';
  static const String _authDomain = 'remarkexame.firebaseapp.com';
  static const String _storageBucket = 'remarkexame.firebasestorage.app';

  /// Returns `true` once real Firebase credentials have been filled in.
  static bool get isConfigured =>
      _webApiKey != 'YOUR_WEB_API_KEY' &&
      _projectId != 'YOUR_PROJECT_ID' &&
      _webAppId != 'YOUR_WEB_APP_ID';

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        return web;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: _webApiKey,
    appId: _webAppId,
    messagingSenderId: _messagingSenderId,
    projectId: _projectId,
    authDomain: _authDomain,
    storageBucket: _storageBucket,
  );
}
