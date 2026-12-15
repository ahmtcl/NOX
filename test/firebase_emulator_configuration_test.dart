import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nox/core/firebase/firebase_emulator_configuration.dart';

void main() {
  test('an emulator request fails closed in release and profile builds', () {
    expect(
      () => FirebaseEmulatorConfiguration.validate(
          requested: true, debugMode: false),
      throwsStateError,
    );
  });

  test('normal builds remain permitted and emulator debug opt-in is permitted',
      () {
    FirebaseEmulatorConfiguration.validate(requested: false, debugMode: false);
    FirebaseEmulatorConfiguration.validate(requested: false, debugMode: true);
    FirebaseEmulatorConfiguration.validate(requested: true, debugMode: true);
  });

  test('test identity cannot point at the live Firebase project', () {
    expect(FirebaseEmulatorConfiguration.options.projectId, 'demo-nox');
    expect(FirebaseEmulatorConfiguration.options.storageBucket,
        'demo-nox.appspot.com');
    expect(FirebaseEmulatorConfiguration.host, '127.0.0.1');
  });

  test(
      'Android native test configuration matches Dart and satisfies SDK format',
      () {
    final native = jsonDecode(
        File('android/app/src/emulator/google-services.json')
            .readAsStringSync()) as Map<String, dynamic>;
    final client = (native['client'] as List).single as Map<String, dynamic>;
    expect(native['project_info']['project_id'],
        FirebaseEmulatorConfiguration.options.projectId);
    expect(native['project_info']['storage_bucket'],
        FirebaseEmulatorConfiguration.options.storageBucket);
    expect(client['client_info']['mobilesdk_app_id'],
        FirebaseEmulatorConfiguration.options.appId);
    expect(client['client_info']['android_client_info']['package_name'],
        'com.nox.nox.emulator');
    expect(client['api_key'].single['current_key'],
        FirebaseEmulatorConfiguration.options.apiKey);
    expect(FirebaseEmulatorConfiguration.options.apiKey,
        matches(RegExp(r'^AIza[A-Za-z0-9_-]{35}$')));
    final production =
        jsonDecode(File('android/app/google-services.json').readAsStringSync());
    expect(production['project_info']['project_id'], isNot('demo-nox'));
  });
}
