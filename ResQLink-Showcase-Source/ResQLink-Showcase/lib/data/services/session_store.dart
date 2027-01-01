import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'browser_storage_stub.dart' if (dart.library.js_interop) 'browser_storage.dart';

/// Keeps the session in the phone's encrypted storage.
abstract interface class SessionStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class SecureSessionStore implements SessionStore {
  const SecureSessionStore();
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) async {
    if (kIsWeb) return readBrowser(key);
    try {
      return await _storage.read(key: key);
    } catch (_) {
      // Unreadable after a restore to another phone: start signed out.
      await _storage.deleteAll();
      return null;
    }
  }

  @override
  Future<void> write(String key, String? value) async {
    if (kIsWeb) return writeBrowser(key, value);
    await (value == null ? _storage.delete(key: key) : _storage.write(key: key, value: value));
  }
}
