import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nox/features/auth/data/firebase_auth_repository.dart';
import 'package:nox/features/auth/domain/auth_failure.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _Google extends Mock implements GoogleSignIn {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel =
      MethodChannel('com.aboutyou.dart_packages.sign_in_with_apple');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  for (final (code, shown) in [
    ('authorization-error/canceled', 'signInCancelled'),
    ('authorization-error/failed', 'genericError'),
  ]) {
    test('Apple answers $code: $shown', () async {
      Object? asked;
      messenger.setMockMethodCallHandler(channel, (call) async {
        asked = call.arguments;
        throw PlatformException(code: code, message: 'x');
      });
      await expectLater(
          FirebaseAuthRepository(firebaseAuth: _Auth(), googleSignIn: _Google())
              .signInWithApple(),
          throwsA(isA<AuthFailure>().having((e) => e.code, 'code', shown)));
      // NOX asks for the name itself.
      expect('$asked', allOf(contains('email'), isNot(contains('fullName'))));
    });
  }
}
