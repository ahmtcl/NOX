import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nox/features/discovery/data/firestore_discovery_repository.dart';
import 'package:nox/features/discovery/domain/discovery_repository.dart';

class Database extends Mock implements FirebaseFirestore {}

void main() {
  test(
      'anonymous discovery uses server cursor and never sends actor UID or reads public documents',
      () async {
    final db = Database();
    final repo = FirestoreDiscoveryRepository(
        firestore: db,
        anonymousInvoke: (data) async {
          expect(data, {'limit': 10, 'cursor': 'b'});
          return {
            'profiles': [
              {'uid': 'c', 'age': 28, 'city': 'İstanbul'}
            ],
            'nextCursor': 'c'
          };
        });
    final page = await repo.getDiscoveryProfiles(
        currentUid: 'client-selected', cursor: 'b');
    expect(page.profiles.single.displayName, isNull);
    expect(page.profiles.single.photoUrls, isNull);
    expect(page.cursor, 'c');
    verifyZeroInteractions(db);
  });
  test(
      'single/batch lookup use same anonymous gateway and missing profile remains missing',
      () async {
    final db = Database();
    final repo = FirestoreDiscoveryRepository(
        firestore: db,
        anonymousInvoke: (data) async {
          expect(data.keys, ['uids']);
          return {
            'profiles': (data['uids'] as List).contains('b')
                ? [
                    {'uid': 'b', 'age': 28}
                  ]
                : [],
            'nextCursor': null
          };
        });
    expect((await repo.getPublicProfile('b'))!.uid, 'b');
    expect(await repo.getPublicProfile('missing'), isNull);
    expect((await repo.getPublicProfilesByIds({'b'})).keys, ['b']);
    verifyZeroInteractions(db);
  });
  test(
      'unexpected protected fields and backend failures have no permissive fallback',
      () async {
    final db = Database();
    final unsafe = FirestoreDiscoveryRepository(
        firestore: db,
        anonymousInvoke: (_) async => {
              'profiles': [
                {
                  'uid': 'b',
                  'displayName': 'protected',
                  'photoUrls': ['secret']
                }
              ]
            });
    await expectLater(
        unsafe.getPublicProfile('b'), throwsA(isA<DiscoveryFailure>()));
    final denied = FirestoreDiscoveryRepository(
        firestore: db,
        anonymousInvoke: (_) async => throw FirebaseFunctionsException(
            code: 'permission-denied', message: 'private'));
    await expectLater(
        denied.getPublicProfile('b'), throwsA(isA<DiscoveryFailure>()));
    verifyZeroInteractions(db);
  });
}
