import 'package:web/web.dart';

/// Browsers offer the app's encrypted storage only on HTTPS, and would keep its
/// key beside the data anyway, so the browser version uses plain local storage.
String? readBrowser(String key) => window.localStorage.getItem('resqlink.$key');

void writeBrowser(String key, String? value) => value == null
    ? window.localStorage.removeItem('resqlink.$key')
    : window.localStorage.setItem('resqlink.$key', value);
