import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';

enum Stage { starting, unreachable, signedOut, verify, profile, ready, wrongApp }

/// Who is signed in, which part of the app they see, and their alerts.
class SessionViewModel extends ChangeNotifier {
  SessionViewModel(this._auth, this._live) {
    _sub = _live.events.listen(_onEvent);
  }

  final AuthRepository _auth;
  final Realtime _live;
  late final StreamSubscription<LiveEvent> _sub;

  Account? account;
  String error = '';
  bool online = false;
  List<Notice> notices = [];
  bool _starting = true;
  bool _unreachable = false;
  final _alerts = StreamController<Notice>.broadcast();

  /// New alerts, shown briefly on whichever screen is open.
  Stream<Notice> get alerts => _alerts.stream;
  int get unread => notices.where((n) => !n.read).length;

  Stage get stage {
    final a = account;
    if (_starting) return Stage.starting;
    if (a == null) return _unreachable ? Stage.unreachable : Stage.signedOut;
    if (!a.role.usesApp) return Stage.wrongApp;
    if (!a.verified) return Stage.verify;
    return a.profileComplete ? Stage.ready : Stage.profile;
  }

  Future<void> start() async {
    _starting = true;
    _unreachable = false;
    error = '';
    notifyListeners();
    try {
      await _enter(await _auth.restore());
    } on Failure catch (e) {
      error = e.message;
      // A refused account goes to sign-in; only a missing server offers a retry.
      _unreachable = e.offline || e.status >= 500;
    }
    _starting = false;
    notifyListeners();
  }

  Future<void> _enter(Account? a) async {
    final joinedBank = a?.bankId != account?.bankId;
    final changed = a?.id != account?.id || joinedBank;
    account = a;
    error = '';
    if (a == null) {
      _live.disconnect();
      notices = [];
      online = false;
    } else if (changed) {
      _live.connect(_auth.token!);
      unawaited(loadNotices());
    }
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async => _enter(await _auth.signIn(email, password));
  Future<void> register(Json fields) async => _enter(await _auth.register(fields));
  Future<void> signInWithFirebase(String idToken, AppRole role) async =>
      _enter(await _auth.signInWithFirebase(idToken, role));
  Future<void> verify(String code) async => _enter(await _auth.verify(code));
  Future<void> resendCode() => _auth.resendCode();
  Future<void> forgotPassword(String email) => _auth.forgotPassword(email);
  Future<void> resetPassword(String email, String code, String password) =>
      _auth.resetPassword(email, code, password);
  Future<void> saveProfile(Json fields) async => _enter(await _auth.saveProfile(fields));
  Future<BloodBank?> myBank() => _auth.myBank();
  Future<void> savePushToken(String token) => _auth.savePushToken(token);

  Future<void> signOut() async {
    await _auth.signOut();
    await _enter(null);
  }

  Future<void> loadNotices() async {
    try {
      notices = await _auth.notices();
      notifyListeners();
    } on Failure {
      // Alerts are refreshed again on the next event or visit.
    }
  }

  Future<void> markRead() async {
    if (unread == 0) return;
    await _auth.markNoticesRead();
    await loadNotices();
  }

  /// Checks the session again, for example after the server closed the connection.
  Future<void> recheck() async {
    try {
      final fresh = await _auth.restore();
      if (fresh == null && account != null) error = 'Your session has ended. Sign in again.';
      final message = error;
      await _enter(fresh);
      if (fresh == null) error = message;
    } on Failure catch (e) {
      if (!e.offline) {
        await _enter(null);
        error = e.message;
      }
    }
    notifyListeners();
  }

  void _onEvent(LiveEvent e) {
    switch (e.name) {
      case 'connected':
        online = true;
        unawaited(loadNotices());
        notifyListeners();
      case 'disconnected':
        online = false;
        notifyListeners();
        if (e.data['byServer'] == true && account != null) unawaited(recheck());
      case 'notification':
        final notice = Notice.fromJson(e.data);
        notices = [notice, ...notices];
        _alerts.add(notice);
        notifyListeners();
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    _alerts.close();
    super.dispose();
  }
}
