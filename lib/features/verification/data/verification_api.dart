import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/firebase/functions_error.dart';

/// [code] is what the server named (`photo`, `face`, `expired`, `waiting`,
/// `verified`, `limit`, `changed`), `accessDenied` or `unavailable`.
class VerificationFailure implements Exception {
  const VerificationFailure(this.code);
  final String code;
}

/// [changed] had the mark until the first photo became another one.
enum VerificationStatus { none, waiting, rejected, verified, changed }

class Verification {
  const Verification(this.status, {this.reason});
  final VerificationStatus status;

  /// Why it was turned down: `different`, `pose` or `unclear`.
  final String? reason;
}

/// Hold up [fingers] fingers at [place]: `cheek`, `chin` or `head`.
class SelfiePose {
  const SelfiePose(this.fingers, this.place);
  factory SelfiePose.from(Map<dynamic, dynamic> data) =>
      SelfiePose(data['fingers'] as int, data['place'] as String);
  final int fingers;
  final String place;
}

class WaitingSelfie {
  const WaitingSelfie(
      {required this.uid, required this.pose, this.name, this.age});
  final String uid;
  final SelfiePose pose;
  final String? name;
  final int? age;
}

class ComparedPhoto {
  const ComparedPhoto(this.sha, this.bytes);
  factory ComparedPhoto.from(Map<dynamic, dynamic> data) => ComparedPhoto(
      data['sha'] as String, base64Decode(data['bytes'] as String));
  final String sha;
  final Uint8List bytes;
}

class SelfieComparison {
  const SelfieComparison(this.selfie, this.photos);
  final ComparedPhoto selfie;
  final List<ComparedPhoto> photos;
}

abstract interface class VerificationApi {
  Future<Verification> own();
  Future<SelfiePose> start();
  Future<void> submit(Uint8List selfie);

  // For administrators; the server checks the account on every call.
  Future<({int total, List<WaitingSelfie> items})> waiting();

  /// Null when the selfie no longer waits.
  Future<SelfieComparison?> comparison(String uid);

  /// Without a [reason] the shown photos are verified.
  Future<void> decide(String uid, SelfieComparison shown, {String? reason});
}

class CallableVerificationApi implements VerificationApi {
  CallableVerificationApi(
      {Future<Object?> Function(String, Map<String, dynamic>)? invoke})
      : _invoke = invoke;
  final Future<Object?> Function(String, Map<String, dynamic>)? _invoke;

  Future<Map<dynamic, dynamic>> _call(String name,
      [Map<String, dynamic> data = const {}]) async {
    try {
      final raw = _invoke != null
          ? await _invoke(name, data)
          : (await FirebaseFunctions.instanceFor(region: 'europe-west1')
                  .httpsCallable(name)
                  .call<Object?>(data))
              .data;
      return raw as Map;
    } on FirebaseFunctionsException catch (e) {
      final details = e.details;
      final reason = details is Map ? details['reason'] : null;
      throw VerificationFailure(reason is String
          ? reason
          : ['permission-denied', 'unauthenticated'].contains(e.plainCode)
              ? 'accessDenied'
              : 'unavailable');
    }
  }

  @override
  Future<Verification> own() async {
    final data = await _call('getVerification');
    return Verification(
        VerificationStatus.values.byName(data['status'] as String),
        reason: data['reason'] as String?);
  }

  @override
  Future<SelfiePose> start() async =>
      SelfiePose.from((await _call('startVerification'))['pose'] as Map);

  @override
  Future<void> submit(Uint8List selfie) =>
      _call('submitVerification', {'selfie': base64Encode(selfie)});

  @override
  Future<({int total, List<WaitingSelfie> items})> waiting() async {
    final data = await _call('getVerificationReviews');
    return (
      total: data['total'] as int,
      items: [
        for (final item in (data['items'] as List).cast<Map>())
          WaitingSelfie(
              uid: item['uid'] as String,
              pose: SelfiePose.from(item['pose'] as Map),
              name: item['name'] as String?,
              age: item['age'] as int?)
      ]
    );
  }

  @override
  Future<SelfieComparison?> comparison(String uid) async {
    final data = await _call('getVerificationReview', {'uid': uid});
    final selfie = data['selfie'] as Map?;
    return selfie == null
        ? null
        : SelfieComparison(ComparedPhoto.from(selfie), [
            for (final photo in (data['photos'] as List).cast<Map>())
              ComparedPhoto.from(photo)
          ]);
  }

  @override
  Future<void> decide(String uid, SelfieComparison shown, {String? reason}) =>
      _call('decideVerification', {
        'uid': uid,
        'selfie': shown.selfie.sha,
        'photos': [for (final photo in shown.photos) photo.sha],
        if (reason != null) 'reason': reason,
      });
}
