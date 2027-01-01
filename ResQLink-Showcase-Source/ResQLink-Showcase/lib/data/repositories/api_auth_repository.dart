import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';
import '../services/api_client.dart';
import '../services/session_store.dart';

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._api, this._store);

  final ApiClient _api;
  final SessionStore _store;
  static const _key = 'session';

  @override
  String? get token => _api.token;

  Account _account(dynamic body) => Account.fromJson(Json.from((body as Map)['user'] as Map));

  Future<Account> _start(dynamic body) async {
    _api.token = (body as Map)['token'] as String;
    await _store.write(_key, _api.token);
    return _account(body);
  }

  @override
  Future<Account?> restore() async {
    _api.token = await _store.read(_key);
    if (_api.token == null) return null;
    try {
      return _account(await _api.get('/me'));
    } on Failure catch (e) {
      if (e.status != 401 && e.code != 'suspended') rethrow;
      await forget();
      if (e.code == 'suspended') rethrow;
      return null;
    }
  }

  @override
  Future<Account> signIn(String email, String password) async =>
      _start(await _api.post('/auth/login', {'email': email, 'password': password}));
  @override
  Future<Account> register(Json fields) async => _start(await _api.post('/auth/register', fields));
  @override
  Future<Account> signInWithFirebase(String idToken, AppRole role) async =>
      _start(await _api.post('/auth/firebase', {'idToken': idToken, 'role': role.name}));
  @override
  Future<Account> verify(String code) async => _account(await _api.post('/auth/verify', {'code': code}));
  @override
  Future<void> resendCode() => _api.post('/auth/resend');
  @override
  Future<void> forgotPassword(String email) => _api.post('/auth/forgot', {'email': email});
  @override
  Future<void> resetPassword(String email, String code, String password) =>
      _api.post('/auth/reset', {'email': email, 'code': code, 'password': password});

  @override
  Future<void> signOut() async {
    try {
      await _api.post('/auth/logout');
    } on Failure {
      // The phone forgets the session either way; it ends by itself on the server.
    }
    await forget();
  }

  @override
  Future<void> forget() async {
    _api.token = null;
    await _store.write(_key, null);
  }

  @override
  Future<Account> saveProfile(Json fields) async => _account(await _api.patch('/me', fields));
  @override
  Future<BloodBank?> myBank() async {
    final bank = (await _api.get('/me') as Map)['bank'];
    return bank == null ? null : BloodBank.fromJson(Json.from(bank as Map));
  }

  @override
  Future<List<Notice>> notices() async => listOf(await _api.get('/notifications'), Notice.fromJson);
  @override
  Future<void> markNoticesRead() => _api.post('/notifications/read');
  @override
  Future<void> savePushToken(String token) => _api.post('/me/push-token', {'token': token});
}
