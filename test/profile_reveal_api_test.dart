import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:nox/features/discovery/data/profile_reveal_api.dart';

void main() {
  test(
      'state and request send no actor and parse only own request/shared result',
      () async {
    final names = <String>[];
    final api = CallableProfileRevealApi(invoke: (name, data) async {
      names.add(name);
      expect(data, {'sessionId': 'a_b'});
      return {'requested': true, 'revealed': false};
    });
    expect((await api.state('a_b')).requested, isTrue);
    expect((await api.request('a_b')).revealed, isFalse);
    expect(names, ['getProfileRevealState', 'requestProfileReveal']);
  });
  test('response containing other request fields is rejected', () async {
    final api = CallableProfileRevealApi(
        invoke: (_, __) async =>
            {'requested': false, 'revealed': false, 'userBWantsReveal': true});
    await expectLater(api.state('a_b'), throwsA(isA<ProfileRevealFailure>()));
  });
  test('profile parses real bytes without using photo URLs', () async {
    final api = CallableProfileRevealApi(invoke: (name, data) async {
      if (name == 'getRevealedProfile')
        return {
          'profile': {'uid': 'b', 'displayName': 'Deniz', 'photoCount': 1}
        };
      expect(name, 'getRevealedPhoto');
      expect(data, {'sessionId': 'a_b', 'index': 0});
      return {'bytes': 'AQID'};
    });
    final profile = await api.profile('a_b');
    expect(profile.profile.displayName, 'Deniz');
    expect(profile.profile.photoUrls, isNull);
    expect(profile.photos.single, [1, 2, 3]);
  });
  test('URL response rejected and permission error has no private details',
      () async {
    final bad = CallableProfileRevealApi(
        invoke: (_, __) async => {
              'profile': {
                'uid': 'b',
                'photoUrls': ['secret'],
                'photoCount': 1
              }
            });
    await expectLater(bad.profile('a_b'), throwsA(isA<ProfileRevealFailure>()));
    final denied = CallableProfileRevealApi(
        invoke: (_, __) async => throw FirebaseFunctionsException(
            code: 'permission-denied', message: 'private'));
    await expectLater(
        denied.request('a_b'),
        throwsA(isA<ProfileRevealFailure>()
            .having((e) => e.code, 'code', 'accessDenied')));
  });
  test('codes spelled with a Turkish dotless i are understood', () async {
    for (final code in ['permıssıon-denıed', 'unauthentıcated']) {
      final api = CallableProfileRevealApi(
          invoke: (_, __) async =>
              throw FirebaseFunctionsException(code: code, message: 'x'));
      await expectLater(
          api.state('a_b'),
          throwsA(isA<ProfileRevealFailure>()
              .having((e) => e.code, 'code', 'accessDenied')));
    }
  });
}
