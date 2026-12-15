import 'package:firebase_core/firebase_core.dart';

/// Explicit opt-in for the isolated Android debug test application.
abstract final class FirebaseEmulatorConfiguration {
  static const enabled = bool.fromEnvironment('NOX_USE_EMULATORS');
  static const projectId = 'demo-nox';
  static const host = '127.0.0.1';
  static const authPort = 9099;
  static const firestorePort = 8080;
  static const functionsPort = 5001;
  static const storagePort = 9199;
  static const options = FirebaseOptions(
    apiKey: 'AIza00000000000000000000000000000000000',
    appId: '1:123456789000:android:0000000000000000000000',
    messagingSenderId: '123456789000',
    projectId: projectId,
    storageBucket: 'demo-nox.appspot.com',
  );

  static void validate({required bool requested, required bool debugMode}) {
    if (requested && !debugMode) {
      throw StateError('Firebase emulators require a debug build.');
    }
  }
}
