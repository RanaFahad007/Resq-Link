import 'package:flutter/foundation.dart';

/// Values chosen at build time, for example:
/// flutter build apk --dart-define=API_URL=https://resqlink.example.com/api
class AppConfig {
  AppConfig._();

  static const _apiUrl = String.fromEnvironment('API_URL');

  /// In a browser the API is on the address the app was opened from. On a
  /// phone the default works over USB: adb reverse tcp:4000 tcp:4000
  static final apiUrl = _apiUrl.isNotEmpty
      ? _apiUrl
      : kIsWeb
      ? '${Uri.base.origin}/api'
      : 'http://localhost:4000/api';

  /// Google and phone sign-in, and background push, need the real Firebase
  /// project on both the app and the API. They stay hidden until this is on.
  static const useFirebase = bool.fromEnvironment('FIREBASE');

  /// Pakistan's public rescue service.
  static const emergencyNumber = '1122';
}
