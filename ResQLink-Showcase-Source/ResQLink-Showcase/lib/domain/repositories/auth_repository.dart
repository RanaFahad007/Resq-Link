class AuthUser {
  final String uid;
  final String? email;
  final String? displayName;
  final String? phoneNumber;

  const AuthUser({
    required this.uid,
    this.email,
    this.displayName,
    this.phoneNumber,
  });
}

class AuthFailure implements Exception {
  final String message;
  const AuthFailure(this.message);

  @override
  String toString() => message;
}

abstract interface class AuthRepository {
  AuthUser? get currentUser;

  Future<AuthUser?> signInWithEmail(String email, String password);

  Future<AuthUser?> createAccount(String email, String password, String name);

  Future<AuthUser?> signInWithGoogle();

  Future<void> sendPasswordReset(String email);

  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    int? forceResendingToken,
    required void Function(AuthUser user) onAutoCompleted,
    required void Function(String message) onFailed,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(String verificationId) onTimeout,
  });

  Future<AuthUser?> signInWithPhoneCode(String verificationId, String smsCode);

  Future<void> updateDisplayName(String displayName);

  Future<void> signOut();
}
