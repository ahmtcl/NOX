import 'functions_error.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../firebase_options.dart';
import 'firebase_emulator_configuration.dart';

abstract final class FirebaseBootstrap {
  static Future<void> initialize() async {
    FirebaseEmulatorConfiguration.validate(
      requested: FirebaseEmulatorConfiguration.enabled,
      debugMode: kDebugMode,
    );
    if (FirebaseEmulatorConfiguration.enabled) {
      // Fail closed: errors here must not fall through to the live bootstrap.
      final app = await Firebase.initializeApp(
        options: FirebaseEmulatorConfiguration.options,
      );
      if (app.options.projectId != FirebaseEmulatorConfiguration.projectId) {
        throw StateError('The emulator build must use demo-nox.');
      }
      await FirebaseAuth.instance.useAuthEmulator(
        FirebaseEmulatorConfiguration.host,
        FirebaseEmulatorConfiguration.authPort,
        automaticHostMapping: false,
      );
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: false,
      );
      FirebaseFirestore.instance.useFirestoreEmulator(
        FirebaseEmulatorConfiguration.host,
        FirebaseEmulatorConfiguration.firestorePort,
        automaticHostMapping: false,
      );
      for (final region in ['us-central1', 'europe-west1']) {
        FirebaseFunctions.instanceFor(region: region).useFunctionsEmulator(
          FirebaseEmulatorConfiguration.host,
          FirebaseEmulatorConfiguration.functionsPort,
          automaticHostMapping: false,
        );
      }
      await FirebaseStorage.instance.useStorageEmulator(
        FirebaseEmulatorConfiguration.host,
        FirebaseEmulatorConfiguration.storagePort,
        automaticHostMapping: false,
      );
      try {
        await FirebaseFunctions.instanceFor(region: 'europe-west1')
            .httpsCallable('getAnonymousProfiles')
            .call<Object?>({'limit': 1});
        debugPrint('NOX emulator Functions connectivity verified.');
      } on FirebaseFunctionsException catch (error) {
        debugPrint(
            'NOX emulator Functions probe: ${error.code}: ${error.message}');
        if (error.plainCode != 'unauthenticated') rethrow;
      }
      debugPrint('NOX emulator services configured: demo-nox (debug only).');
      return;
    }
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      await FirebaseAppCheck.instance.activate(
        androidProvider: kReleaseMode
            ? AndroidProvider.playIntegrity
            : AndroidProvider.debug,
        appleProvider:
            kReleaseMode ? AppleProvider.deviceCheck : AppleProvider.debug,
      );
    } on FirebaseException {
      // Firebase configuration errors are handled by the app shell.
    }
  }
}
