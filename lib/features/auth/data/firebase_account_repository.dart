import '../../../core/firebase/functions_error.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../domain/account_repository.dart';
import '../domain/auth_failure.dart';

class FirebaseAccountRepository implements AccountRepository {
  FirebaseAccountRepository({FirebaseAuth? auth, GoogleSignIn? googleSignIn})
      : _auth = auth ?? FirebaseAuth.instance,
        _google = googleSignIn ?? GoogleSignIn(scopes: const ['email']);
  final FirebaseAuth _auth;
  final GoogleSignIn _google;

  bool _uses(String provider) =>
      _auth.currentUser?.providerData.any((p) => p.providerId == provider) ??
      false;

  @override
  bool get usesPassword => _uses('password');

  @override
  Future<void> deleteAccount({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) throw const AuthFailure('genericError');
    try {
      await _confirmIdentity(user, password);
      // The server accepts only a token that proves this fresh sign-in.
      await user.getIdToken(true);
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('deleteAccount',
              options:
                  HttpsCallableOptions(timeout: const Duration(minutes: 5)))
          .call<Object?>(<String, dynamic>{});
    } on AuthFailure {
      rethrow;
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(mapFirebaseAuthErrorCode(error.code));
    } on FirebaseFunctionsException catch (error) {
      throw AuthFailure(
          error.plainCode == 'unavailable' ? 'networkError' : 'genericError');
    } catch (_) {
      throw const AuthFailure('genericError');
    }
    // The account is gone; the rest only clears this device.
    try {
      await _google.signOut();
    } catch (_) {}
    await _auth.signOut();
  }

  Future<void> _confirmIdentity(User user, String? password) async {
    if (usesPassword) {
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(
          email: user.email ?? '', password: password ?? ''));
      return;
    }
    if (_uses('google.com')) {
      final account = await _google.signIn();
      if (account == null) throw const AuthFailure('signInCancelled');
      final tokens = await account.authentication;
      await user.reauthenticateWithCredential(GoogleAuthProvider.credential(
          accessToken: tokens.accessToken, idToken: tokens.idToken));
      return;
    }
    if (_uses('apple.com')) {
      final result = await user.reauthenticateWithProvider(AppleAuthProvider());
      final code = result.additionalUserInfo?.authorizationCode;
      // Apple requires revoking its token when an account is deleted.
      if (code != null) await _auth.revokeTokenWithAuthorizationCode(code);
      return;
    }
    throw const AuthFailure('genericError');
  }
}
