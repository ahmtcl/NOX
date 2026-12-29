import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../firebase_options.dart';
import '../data/firebase_account_repository.dart';
import '../data/firebase_auth_repository.dart';
import '../domain/account_repository.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_user.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(),
);

final accountRepositoryProvider =
    Provider<AccountRepository>((ref) => FirebaseAccountRepository());

/// Apple sign-in on Android needs a separate web service that NOX has not set
/// up, so the button is offered only where it works.
final appleSignInAvailableProvider =
    Provider<bool>((ref) => defaultTargetPlatform != TargetPlatform.android);

/// Google sign-in on iPhone needs a client of its own; `ios/google-sign-in.js`
/// adds it. Until then the button would only lead to an error.
final googleSignInAvailableProvider = Provider<bool>((ref) =>
    defaultTargetPlatform != TargetPlatform.iOS ||
    DefaultFirebaseOptions.ios.iosClientId != null);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  StreamSubscription<AuthUser?>? _subscription;
  AuthUser? _user;

  @override
  AuthState build() {
    _subscription = ref.read(authRepositoryProvider).authStateChanges().listen(
          _setUser,
          onError: (_, __) => state = const AuthState.error('genericError'),
        );
    ref.onDispose(() => _subscription?.cancel());
    return const AuthState.loading();
  }

  void _setUser(AuthUser? user) {
    _user = user;
    state = user == null
        ? const AuthState.unauthenticated()
        : user.emailVerified
            ? AuthState.authenticated(user)
            : AuthState.verificationRequired(user);
  }

  Future<void> signIn(String email, String password) => _perform(
        () => ref.read(authRepositoryProvider).signInWithEmail(email, password),
      );
  Future<void> register(String email, String password) => _perform(
        () =>
            ref.read(authRepositoryProvider).registerWithEmail(email, password),
      );
  Future<void> resetPassword(String email) => _perform(
        () => ref.read(authRepositoryProvider).sendPasswordResetEmail(email),
        changesAccount: false,
      );
  Future<void> resendVerification() => _perform(
        () => ref.read(authRepositoryProvider).sendEmailVerification(),
        changesAccount: false,
      );
  Future<void> signInWithGoogle() =>
      _perform(() => ref.read(authRepositoryProvider).signInWithGoogle());
  Future<void> signInWithApple() =>
      _perform(() => ref.read(authRepositoryProvider).signInWithApple());
  Future<void> signOut() =>
      _perform(() => ref.read(authRepositoryProvider).signOut());

  Future<void> checkVerification() async {
    state = const AuthState.loading();
    try {
      _setUser(await ref.read(authRepositoryProvider).reloadCurrentUser());
    } on AuthFailure catch (error) {
      _fail(error);
    }
  }

  /// Reports the error to listeners, then returns to the account that is still
  /// signed in, so a failed action never strands or logs out a member.
  void _fail(AuthFailure error) {
    state = AuthState.error(error.code);
    if (_user != null) _setUser(_user);
  }

  Future<void> _perform(Future<void> Function() action,
      {bool changesAccount = true}) async {
    if (state.isLoading) return;
    state = const AuthState.loading();
    try {
      await action();
      // Sign-in and sign-out arrive through the auth stream. Actions such as a
      // password reset change no account, so leave the loading state here.
      if (!changesAccount && state.isLoading) _setUser(_user);
    } on AuthFailure catch (error) {
      _fail(error);
    }
  }
}
