import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class FirebaseAuthService {
  FirebaseAuthService._();

  static final FirebaseAuthService instance = FirebaseAuthService._();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  static Future<void> initializeGoogleSignIn() =>
      GoogleSignIn.instance.initialize();

  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<UserCredential> createAccount(String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email, password: password);

  Future<UserCredential> signInWithGoogle() async {
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw FirebaseAuthException(
        code: 'missing-google-token',
        message: 'Google did not return an ID token.',
      );
    }
    return _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email);

  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    int? forceResendingToken,
    required PhoneVerificationCompleted verificationCompleted,
    required PhoneVerificationFailed verificationFailed,
    required PhoneCodeSent codeSent,
    required PhoneCodeAutoRetrievalTimeout codeAutoRetrievalTimeout,
  }) => _auth.verifyPhoneNumber(
    phoneNumber: phoneNumber,
    forceResendingToken: forceResendingToken,
    verificationCompleted: verificationCompleted,
    verificationFailed: verificationFailed,
    codeSent: codeSent,
    codeAutoRetrievalTimeout: codeAutoRetrievalTimeout,
  );

  Future<UserCredential> signInWithCredential(AuthCredential credential) =>
      _auth.signInWithCredential(credential);

  Future<UserCredential> signInWithPhoneCode(
    String verificationId,
    String smsCode,
  ) => _auth.signInWithCredential(
    PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode,
    ),
  );

  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } finally {
      await _auth.signOut();
    }
  }
}

String mapFirebaseAuthError(FirebaseAuthException error) =>
    switch (error.code) {
      'invalid-email' => 'Enter a valid email address.',
      'invalid-credential' || 'wrong-password' || 'user-not-found' =>
        'Those sign-in details do not match an account.',
      'email-already-in-use' => 'An account already exists for this email.',
      'weak-password' => 'Choose a stronger password (at least 6 characters).',
      'user-disabled' => 'This account is disabled. Contact ResQLink support.',
      'operation-not-allowed' =>
        'This sign-in method is not enabled in Firebase Authentication yet.',
      'invalid-phone-number' => 'Enter a valid phone number with country code.',
      'invalid-verification-code' => 'That SMS code is incorrect. Try again.',
      'session-expired' => 'That SMS code expired. Request a new code.',
      'quota-exceeded' => 'SMS quota reached. Try again later.',
      'too-many-requests' => 'Too many attempts. Wait a little and try again.',
      'network-request-failed' => 'Network error. Check your connection.',
      _ => error.message ?? 'Authentication failed. Please try again.',
    };
