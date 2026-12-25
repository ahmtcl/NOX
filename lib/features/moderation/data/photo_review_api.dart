import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/firebase/functions_error.dart';

/// [code] is `accessDenied`, `changed` or `unavailable`.
class PhotoReviewFailure implements Exception {
  const PhotoReviewFailure(this.code);
  final String code;
}

class WaitingPhoto {
  const WaitingPhoto(
      {required this.id, required this.reason, this.name, this.age});
  final String id, reason;
  final String? name;
  final int? age;
}

/// The picture, and the exact version of it a decision will apply to.
class ReviewedPhoto {
  const ReviewedPhoto(this.bytes, this.sha);
  final Uint8List bytes;
  final String sha;
}

enum PhotoDecision { approve, reject, undo }

abstract interface class PhotoReviewApi {
  /// Whether this account may review. It only decides what the app offers; the
  /// server checks the account on every call.
  Future<bool> allowed();
  Future<({int total, List<WaitingPhoto> items})> waiting();

  /// Null when the photo no longer waits.
  Future<ReviewedPhoto?> photo(String id);
  Future<void> decide(String id, String sha, PhotoDecision decision);
}

class CallablePhotoReviewApi implements PhotoReviewApi {
  CallablePhotoReviewApi(
      {Future<Object?> Function(String, Map<String, dynamic>)? invoke})
      : _invoke = invoke;
  final Future<Object?> Function(String, Map<String, dynamic>)? _invoke;

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    try {
      final raw = _invoke != null
          ? await _invoke(name, data)
          : (await FirebaseFunctions.instanceFor(region: 'europe-west1')
                  .httpsCallable(name)
                  .call<Object?>(data))
              .data;
      return Map<String, dynamic>.from(raw as Map);
    } on FirebaseFunctionsException catch (e) {
      throw PhotoReviewFailure(switch (e.plainCode) {
        'permission-denied' || 'unauthenticated' => 'accessDenied',
        'failed-precondition' || 'not-found' => 'changed',
        _ => 'unavailable',
      });
    }
  }

  @override
  Future<bool> allowed() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdTokenResult();
    return token?.claims?['admin'] == true;
  }

  @override
  Future<({int total, List<WaitingPhoto> items})> waiting() async {
    final data = await _call('getPhotoReviews', const {});
    return (
      total: data['total'] as int,
      items: [
        for (final item in (data['items'] as List).cast<Map>())
          WaitingPhoto(
              id: item['id'] as String,
              reason: item['reason'] as String,
              name: item['name'] as String?,
              age: item['age'] as int?)
      ]
    );
  }

  @override
  Future<ReviewedPhoto?> photo(String id) async {
    final data = await _call('getReviewPhoto', {'id': id});
    final bytes = data['bytes'] as String?;
    return bytes == null
        ? null
        : ReviewedPhoto(base64Decode(bytes), data['sha'] as String);
  }

  @override
  Future<void> decide(String id, String sha, PhotoDecision decision) =>
      _call('decidePhoto', {'id': id, 'sha': sha, 'decision': decision.name});
}
