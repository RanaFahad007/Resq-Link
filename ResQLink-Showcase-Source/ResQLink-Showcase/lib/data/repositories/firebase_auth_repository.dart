import 'package:firebase_auth/firebase_auth.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/firebase_auth_service.dart';

class FirebaseAuthRepository implements AuthRepository {
  final FirebaseAuthService _service;

  FirebaseAuthRepository({FirebaseAuthService? service})
    : _service = service ?? FirebaseAuthService.instance;

  static AuthUser? _mapUser(User? user) => user == null
      ? null
      : AuthUser(
          uid: user.uid,
          email: user.email,
          displayName: user.displayName,
          phoneNumber: user.phoneNumber,
        );

  @override
  AuthUser? get currentUser => _mapUser(_service.currentUser);

  @override
  Future<AuthUser?> signInWithEmail(String email, String password) async {
    try {
      final credential = await _service.signInWithEmail(email, password);
      return _mapUser(credential.user);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(mapFirebaseAuthError(error));
    } catch (_) {
      throw const AuthFailure('Could not sign in. Try again.');
    }
  }

  @override
  Future<AuthUser?> createAccount(
    String email,
    String password,
    String name,
  ) async {
    try {
      final credential = await _service.createAccount(email, password);
      await credential.user?.updateDisplayName(name);
      return _mapUser(credential.user);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(mapFirebaseAuthError(error));
    } catch (_) {
      throw const AuthFailure('Could not create your account.');
    }
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    try {
      final credential = await _service.signInWithGoogle();
      return _mapUser(credential.user);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(mapFirebaseAuthError(error));
    } catch (error) {
      final message = error.toString().toLowerCase();
      throw AuthFailure(
        message.contains('cancel')
            ? 'Google sign-in was cancelled.'
            : 'Google sign-in failed. Check the Firebase Google provider setup.',
      );
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _service.sendPasswordReset(email);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(mapFirebaseAuthError(error));
    }
  }

  @override
  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    int? forceResendingToken,
    required void Function(AuthUser user) onAutoCompleted,
    required void Function(String message) onFailed,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(String verificationId) onTimeout,
  }) async {
    try {
      await _service.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        forceResendingToken: forceResendingToken,
        verificationCompleted: (credential) async {
          try {
            final result = await _service.signInWithCredential(credential);
            final mapped = _mapUser(result.user);
            if (mapped != null) onAutoCompleted(mapped);
          } on FirebaseAuthException catch (error) {
            onFailed(mapFirebaseAuthError(error));
          }
        },
        verificationFailed: (error) => onFailed(mapFirebaseAuthError(error)),
        codeSent: onCodeSent,
        codeAutoRetrievalTimeout: onTimeout,
      );
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(mapFirebaseAuthError(error));
    }
  }

  @override
  Future<AuthUser?> signInWithPhoneCode(
    String verificationId,
    String smsCode,
  ) async {
    try {
      final credential = await _service.signInWithPhoneCode(
        verificationId,
        smsCode,
      );
      return _mapUser(credential.user);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(mapFirebaseAuthError(error));
    }
  }

  @override
  Future<void> updateDisplayName(String displayName) async {
    await _service.currentUser?.updateDisplayName(displayName);
  }

  @override
  Future<void> signOut() => _service.signOut();
}
