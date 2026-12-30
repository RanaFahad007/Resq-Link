import 'package:path/path.dart' as paths;
import 'package:sqflite/sqflite.dart';

class LocalProfileStore {
  LocalProfileStore._();

  static final LocalProfileStore instance = LocalProfileStore._();
  Database? _database;

  Future<void> initialize() async {
    final location = await getDatabasesPath();
    _database = await openDatabase(
      paths.join(location, 'resqlink_local.db'),
      version: 1,
      onCreate: (db, version) => db.execute('''
        CREATE TABLE auth_profiles (
          uid TEXT PRIMARY KEY NOT NULL,
          role TEXT NOT NULL,
          full_name TEXT NOT NULL,
          email TEXT,
          phone TEXT,
          city TEXT,
          address TEXT,
          updated_at INTEGER NOT NULL
        )
      '''),
    );
  }

  Database get _db =>
      _database ?? (throw StateError('LocalProfileStore not initialized'));

  Future<void> saveProfile({
    required String uid,
    required String role,
    required Map<String, String> fields,
  }) async {
    await _db.insert('auth_profiles', {
      'uid': uid,
      'role': role,
      'full_name': fields['Full name'] ?? '',
      'email': fields['Email address'],
      'phone': fields['Phone number'],
      'city': fields['City'],
      'address': fields['Address'],
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> removeProfile(String uid) =>
      _db.delete('auth_profiles', where: 'uid = ?', whereArgs: [uid]);
}
