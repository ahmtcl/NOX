import 'package:cloud_firestore/cloud_firestore.dart';

import '../../auth/domain/auth_user.dart';
import '../../discovery/domain/public_profile.dart';
import '../domain/profile_repository.dart';
import '../domain/profile_setup_draft.dart';
import '../domain/user_profile.dart';

class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _firestore;

  @override
  Future<void> createOrUpdateProfile(
      AuthUser user, ProfileSetupDraft draft) async {
    final userRef = _firestore.collection('users').doc(user.id);
    final profileRef = _firestore.collection('profiles').doc(user.id);
    final publicProfileRef =
        _firestore.collection('publicProfiles').doc(user.id);
    try {
      await _firestore.runTransaction((transaction) async {
        final snapshots = await Future.wait(
            [transaction.get(userRef), transaction.get(profileRef)]);
        final metadata = UserMetadata(
                uid: user.id,
                email: user.email,
                emailVerified: user.emailVerified,
                profileCompleted: true)
            .toFirestore();
        final privateProfile = UserProfile.fromSetupDraft(user.id, draft);
        final profile = privateProfile.toFirestore();
        final publicProfile =
            PublicProfile.fromPrivateProfile(privateProfile).toFirestore();
        final preferences = UserPreferences(
                uid: user.id,
                preferredGender: draft.preferredGender,
                photoInDiscovery: draft.photoInDiscovery)
            .toFirestore();
        final now = FieldValue.serverTimestamp();
        metadata['updatedAt'] = now;
        profile['updatedAt'] = now;
        publicProfile['updatedAt'] = now;
        if (!snapshots[0].exists) metadata['createdAt'] = now;
        if (!snapshots[1].exists) profile['createdAt'] = now;
        transaction.set(userRef, metadata, SetOptions(merge: true));
        transaction.set(profileRef, profile, SetOptions(merge: true));
        transaction.set(
            publicProfileRef, publicProfile, SetOptions(merge: true));
        transaction.set(_firestore.collection('preferences').doc(user.id),
            {...preferences, 'updatedAt': now}, SetOptions(merge: true));
      });
    } on FirebaseException catch (error) {
      throw ProfileFailure(
          error.code == 'unavailable' ? 'networkError' : 'saveFailed');
    } on Exception {
      throw const ProfileFailure('saveFailed');
    }
  }

  @override
  Future<UserProfile?> getProfile(String uid) async {
    try {
      final snapshot = await _firestore.collection('profiles').doc(uid).get();
      return snapshot.exists
          ? UserProfile.fromFirestore(snapshot.data()!)
          : null;
    } on FirebaseException catch (error) {
      throw ProfileFailure(
          error.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  @override
  Future<void> updateProfile(UserProfile profile) async {
    try {
      final now = FieldValue.serverTimestamp();
      // Photos are owned by ProfilePhotoRepository. Writing the editor's copy
      // here could undo an upload that finished after the editor was opened.
      final data = profile.toFirestore()..remove('photoUrls');
      final batch = _firestore.batch()
        ..set(_firestore.collection('profiles').doc(profile.uid),
            {...data, 'updatedAt': now}, SetOptions(merge: true));
      if (isAdultBirthDate(profile.birthDate)) {
        // Keep discovery in step with the edit, but never flip the member's
        // own discoveryEnabled choice.
        final public = PublicProfile.fromPrivateProfile(profile).toFirestore()
          ..remove('photoUrls')
          ..remove('discoveryEnabled');
        batch.set(_firestore.collection('publicProfiles').doc(profile.uid),
            {...public, 'updatedAt': now}, SetOptions(merge: true));
      }
      await batch.commit();
    } on FirebaseException catch (error) {
      throw ProfileFailure(
          error.code == 'unavailable' ? 'networkError' : 'saveFailed');
    }
  }

  @override
  Future<UserPreferences?> getPreferences(String uid) async {
    try {
      final snapshot =
          await _firestore.collection('preferences').doc(uid).get();
      return snapshot.exists
          ? UserPreferences.fromFirestore(snapshot.data()!)
          : null;
    } on FirebaseException catch (error) {
      throw ProfileFailure(
          error.code == 'unavailable' ? 'networkError' : 'loadFailed');
    }
  }

  @override
  Future<void> updatePreferences(UserPreferences preferences) async {
    try {
      final now = FieldValue.serverTimestamp();
      final batch = _firestore.batch()
        ..set(
            _firestore.collection('preferences').doc(preferences.uid),
            {...preferences.toFirestore(), 'updatedAt': now},
            SetOptions(merge: true));
      if (preferences.discoveryEnabled != null) {
        // Discovery reads visibility from the public profile.
        batch.set(
            _firestore.collection('publicProfiles').doc(preferences.uid),
            {
              'uid': preferences.uid,
              'discoveryEnabled': preferences.discoveryEnabled,
              'updatedAt': now
            },
            SetOptions(merge: true));
      }
      await batch.commit();
    } on FirebaseException catch (error) {
      throw ProfileFailure(
          error.code == 'unavailable' ? 'networkError' : 'saveFailed');
    }
  }
}
