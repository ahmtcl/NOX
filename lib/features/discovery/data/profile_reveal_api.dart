import '../../../core/firebase/functions_error.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_functions/cloud_functions.dart';
import '../domain/public_profile.dart';

class ProfileRevealFailure implements Exception {
  const ProfileRevealFailure(this.code);
  final String code;
}

class ProfileRevealState {
  const ProfileRevealState({required this.requested, required this.revealed});

  /// [requested] is only the caller's own consent; [revealed] needs both.
  final bool requested, revealed;
}

class RevealedProfile {
  const RevealedProfile(this.profile, this.photos);
  final PublicProfile profile;
  final List<Uint8List> photos;
}

abstract interface class ProfileRevealApi {
  Future<ProfileRevealState> state(String sessionId);
  Future<ProfileRevealState> request(String sessionId);
  Future<RevealedProfile> profile(String sessionId);
}

class CallableProfileRevealApi implements ProfileRevealApi {
  CallableProfileRevealApi(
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
      throw ProfileRevealFailure(
          ['permission-denied', 'unauthenticated'].contains(e.plainCode)
              ? 'accessDenied'
              : 'unavailable');
    } catch (_) {
      throw const ProfileRevealFailure('unavailable');
    }
  }

  Future<ProfileRevealState> _state(String name, String id) async {
    final data = await _call(name, {'sessionId': id});
    if (data['requested'] is! bool ||
        data['revealed'] is! bool ||
        data.keys.any((key) => key != 'requested' && key != 'revealed'))
      throw const ProfileRevealFailure('invalidResponse');
    return ProfileRevealState(
        requested: data['requested'] as bool,
        revealed: data['revealed'] as bool);
  }

  @override
  Future<ProfileRevealState> state(String sessionId) =>
      _state('getProfileRevealState', sessionId);
  @override
  Future<ProfileRevealState> request(String sessionId) =>
      _state('requestProfileReveal', sessionId);
  @override
  Future<RevealedProfile> profile(String sessionId) async {
    final data = await _call('getRevealedProfile', {'sessionId': sessionId});
    final raw = Map<String, dynamic>.from(data['profile'] as Map);
    if (raw.containsKey('photoUrls') ||
        raw['photoCount'] is! int ||
        (raw['photoCount'] as int) < 0 ||
        (raw['photoCount'] as int) > 6)
      throw const ProfileRevealFailure('invalidResponse');
    final photos = <Uint8List>[];
    for (var i = 0; i < (raw['photoCount'] as int); i++) {
      final photo =
          await _call('getRevealedPhoto', {'sessionId': sessionId, 'index': i});
      // Null while the server has not approved the photo.
      final bytes = photo['bytes'] as String?;
      if (bytes != null) photos.add(base64Decode(bytes));
    }
    return RevealedProfile(
        PublicProfile.fromFirestore(raw), List.unmodifiable(photos));
  }
}
