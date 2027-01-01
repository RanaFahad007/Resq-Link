/// Values chosen at build time, for example:
/// flutter run --dart-define=API_URL=http://192.168.1.10:4000/api
class AppConfig {
  AppConfig._();

  /// The default works on any emulator or USB phone once its port 4000 is
  /// forwarded to the computer: adb reverse tcp:4000 tcp:4000
  static const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:4000/api');

  /// Google and phone sign-in, and background push, need the real Firebase
  /// project on both the app and the API. They stay hidden until this is on.
  static const useFirebase = bool.fromEnvironment('FIREBASE');

  /// Pakistan's public rescue service.
  static const emergencyNumber = '1122';
}
