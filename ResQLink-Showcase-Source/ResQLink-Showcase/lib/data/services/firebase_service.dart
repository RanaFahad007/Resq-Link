import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../domain/repositories/repositories.dart';
import '../../firebase_options.dart';

/// Google and phone sign-in, and push messages. Used only with the real
/// Firebase project (see AppConfig.useFirebase). Firebase proves who the
/// person is; the ResQLink API then issues the session.
class FirebaseService {
  FirebaseService._();

  static Future<FirebaseService> start() async {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    await GoogleSignIn.instance.initialize();
    return FirebaseService._();
  }

  FirebaseAuth get _auth => FirebaseAuth.instance;

  Future<String> _idToken(AuthCredential credential) async {
    try {
      final result = await _auth.signInWithCredential(credential);
      return (await result.user!.getIdToken())!;
    } on FirebaseAuthException catch (e) {
      throw Failure(_message(e));
    }
  }

  /// Returns null when the person closes the Google window.
  Future<String?> google() async {
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw const Failure('Google did not confirm this account. Try again.');
      return await _idToken(GoogleAuthProvider.credential(idToken: token));
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw const Failure('Google sign-in is not available on this phone.');
    }
  }

  Future<void> sendSms(
    String phone,
    void Function(String verificationId) sent,
    void Function(Failure) failed,
  ) => _auth.verifyPhoneNumber(
    phoneNumber: phone,
    verificationCompleted: (_) {},
    verificationFailed: (e) => failed(Failure(_message(e))),
    codeSent: (id, _) => sent(id),
    codeAutoRetrievalTimeout: (_) {},
  );

  Future<String> confirmSms(String verificationId, String code) =>
      _idToken(PhoneAuthProvider.credential(verificationId: verificationId, smsCode: code));

  Future<String?> pushToken() async {
    await FirebaseMessaging.instance.requestPermission();
    // The API addresses phones by this token; the replacement needs a different server setup.
    // ignore: deprecated_member_use
    return FirebaseMessaging.instance.getToken();
  }

  Future<void> signOut() async {
    // ignore: deprecated_member_use
    await FirebaseMessaging.instance.deleteToken();
    await GoogleSignIn.instance.signOut();
    await _auth.signOut();
  }

  static String _message(FirebaseAuthException e) => switch (e.code) {
    'invalid-phone-number' => 'Enter a valid phone number with its country code.',
    'invalid-verification-code' => 'That code is wrong. Try again.',
    'session-expired' => 'That code has expired. Ask for a new one.',
    'quota-exceeded' || 'too-many-requests' => 'Too many attempts. Try again later.',
    'operation-not-allowed' => 'This sign-in method is not switched on in Firebase yet.',
    'network-request-failed' => 'Cannot reach Firebase. Check your connection.',
    _ => 'Sign-in failed. Try again.',
  };
}
