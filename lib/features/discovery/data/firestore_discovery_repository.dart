import '../../../core/firebase/functions_error.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../domain/discovery_repository.dart';
import '../domain/discovery_filter.dart';
import '../domain/public_profile.dart';

class FirestoreDiscoveryRepository
    implements DiscoveryRepository, BlockedMembers {
  FirestoreDiscoveryRepository(
      {FirebaseFirestore? firestore,
      Future<Object?> Function(Map<String, dynamic>)? anonymousInvoke})
      : _firestore = firestore ?? FirebaseFirestore.instance,
        _anonymousInvoke = anonymousInvoke;
  final FirebaseFirestore _firestore;
  final Future<Object?> Function(Map<String, dynamic>)? _anonymousInvoke;
  Future<Map<String, dynamic>> _anonymous(Map<String, dynamic> data) async {
    try {
      if (_anonymousInvoke != null) {
        return Map<String, dynamic>.from(await _anonymousInvoke(data) as Map);
      }
      final result = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('getAnonymousProfiles')
          .call<Object?>(data);
      return Map<String, dynamic>.from(result.data as Map);
    } on FirebaseFunctionsException catch (error) {
      throw DiscoveryFailure(
          error.plainCode == 'unavailable' ? 'networkError' : 'loadFailed');
    } catch (_) {
      throw const DiscoveryFailure('loadFailed');
    }
  }

  List<PublicProfile> _profiles(Map<String, dynamic> data) {
    try {
      return (data['profiles'] as List).map((p) {
        final row = Map<String, dynamic>.from(p as Map);
        if (row.containsKey('photoUrls')) {
          throw const DiscoveryFailure('loadFailed');
        }
        return PublicProfile.fromFirestore(row);
      }).toList();
    } catch (_) {
      throw const DiscoveryFailure('loadFailed');
    }
  }

  @override
  Future<PublicProfile?> getPublicProfile(String uid) async {
    try {
      final profiles = _profiles(await _anonymous({
        'uids': [uid]
      }));
      return profiles.firstOrNull;
    } on FirebaseException catch (e) {
      throw DiscoveryFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  @override
  Future<Map<String, PublicProfile>> getPublicProfilesByIds(Set<String> uids) =>
      _byIds(uids);

  @override
  Future<Map<String, PublicProfile>> getBlockedMembers(Set<String> uids) =>
      _byIds(uids, blocked: true);

  Future<Map<String, PublicProfile>> _byIds(Set<String> uids,
      {bool blocked = false}) async {
    if (uids.isEmpty) return {};
    try {
      // The gateway answers at most ten ids per call.
      final ids = uids.toList();
      final pages = await Future.wait([
        for (var i = 0; i < ids.length; i += 10)
          _anonymous({
            'uids': ids.skip(i).take(10).toList(),
            if (blocked) 'blocked': true
          })
      ]);
      final profiles = pages.expand(_profiles);
      return {for (final profile in profiles) profile.uid: profile};
    } on FirebaseException catch (e) {
      throw DiscoveryFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  @override
  Future<DiscoveryPage> getDiscoveryProfiles(
      {required String currentUid,
      Object? cursor,
      int pageSize = 10,
      DiscoveryFilter filter = const DiscoveryFilter()}) async {
    try {
      final data = await _anonymous({
        'limit': pageSize,
        if (cursor is String) 'cursor': cursor,
        if (filter.count > 0) 'filter': filter.toRequest()
      });
      return DiscoveryPage(
          profiles: _profiles(data), cursor: data['nextCursor']);
    } on FirebaseException catch (e) {
      throw DiscoveryFailure(
          e.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  @override
  Future<void> createOrUpdatePublicProfile(PublicProfile profile) async {
    try {
      await _firestore.collection('publicProfiles').doc(profile.uid).set(
          {...profile.toFirestore(), 'updatedAt': FieldValue.serverTimestamp()},
          SetOptions(merge: true));
    } on FirebaseException catch (e) {
      throw DiscoveryFailure(
          e.code == 'unavailable' ? 'networkError' : 'saveFailed');
    }
  }
}
