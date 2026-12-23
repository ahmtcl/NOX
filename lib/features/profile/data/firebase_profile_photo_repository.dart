import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../domain/profile_photo.dart';

class FirebaseProfilePhotoRepository implements ProfilePhotoRepository {
  FirebaseProfilePhotoRepository(
      {FirebaseFirestore? firestore, FirebaseStorage? storage})
      : _firestore = firestore ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance;
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  @override
  Future<void> add(String uid, Uint8List jpeg) async {
    final profile = _firestore.collection('profiles').doc(uid);
    try {
      // Firestore's generated id is only used as a unique file name.
      final file = _storage
          .ref('users/$uid/photos/${profile.collection('_').doc().id}.jpg');
      await file.putData(jpeg, SettableMetadata(contentType: 'image/jpeg'));
      try {
        await _firestore.runTransaction((transaction) async {
          final snapshot = await transaction.get(profile);
          if (!snapshot.exists) throw const PhotoFailure('saveFailed');
          final current = (snapshot.data()?['photoUrls'] as List?) ?? const [];
          if (current.length >= maximumProfilePhotos) {
            throw const PhotoFailure('limit');
          }
          transaction.update(profile, {
            // A gs:// reference carries no public download token.
            'photoUrls': [...current, 'gs://${file.bucket}/${file.fullPath}'],
            'updatedAt': FieldValue.serverTimestamp(),
          });
        });
      } catch (_) {
        await _discard(file);
        rethrow;
      }
    } on FirebaseException catch (error) {
      throw PhotoFailure(_code(error));
    }
  }

  @override
  Future<void> remove(String uid, String reference) async {
    try {
      // Unlink first: other members can only reach linked photos.
      await _firestore.collection('profiles').doc(uid).update({
        'photoUrls': FieldValue.arrayRemove([reference]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw PhotoFailure(_code(error));
    }
    try {
      await _discard(_own(uid, reference));
    } on PhotoFailure {
      // A legacy link to a file outside the member's folder: unlinking is all
      // that can be done.
    }
  }

  @override
  Future<Uint8List> load(String uid, String reference) async {
    try {
      final bytes = await _own(uid, reference).getData(maximumPhotoBytes);
      if (bytes == null) throw const PhotoFailure('loadFailed');
      return bytes;
    } on FirebaseException {
      throw const PhotoFailure('loadFailed');
    }
  }

  Reference _own(String uid, String reference) {
    final Reference file;
    try {
      file = _storage.refFromURL(reference);
    } catch (_) {
      throw const PhotoFailure('loadFailed');
    }
    if (!file.fullPath.startsWith('users/$uid/')) {
      throw const PhotoFailure('loadFailed');
    }
    return file;
  }

  /// Best effort: an unlinked file is only readable by its owner.
  Future<void> _discard(Reference file) async {
    try {
      await file.delete();
    } on FirebaseException {
      return;
    }
  }

  String _code(FirebaseException error) =>
      const {'unavailable', 'retry-limit-exceeded'}.contains(error.code)
          ? 'networkError'
          : 'saveFailed';
}
