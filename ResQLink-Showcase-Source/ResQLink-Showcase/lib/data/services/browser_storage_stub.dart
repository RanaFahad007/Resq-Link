/// Takes the place of browser_storage.dart on phones, where it is never used.
String? readBrowser(String key) => throw UnsupportedError('Browser only');
void writeBrowser(String key, String? value) => throw UnsupportedError('Browser only');
