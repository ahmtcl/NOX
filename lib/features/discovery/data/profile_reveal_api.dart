import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_functions/cloud_functions.dart';
import '../domain/public_profile.dart';

class ProfileRevealFailure implements Exception {
  const ProfileRevealFailure(this.code);
  final String code;
}

class ProfileRevealState {
  const ProfileRevealState(
      {required this.requested,
      required this.revealed,
      this.ownMessages = 0,
      this.otherMessages = 0,
      this.requiredMessages = 0});
  final bool requested, revealed;

  /// Talk first: how many of the required messages each person has sent.
  final int ownMessages, otherMessages, requiredMessages;
  bool get canRequest =>
      ownMessages >= requiredMessages && otherMessages >= requiredMessages;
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
          ['permission-denied', 'unauthenticated'].contains(e.code)
              ? 'accessDenied'
              : 'unavailable');
    } catch (_) {
      throw const ProfileRevealFailure('unavailable');
    }
  }

  static const _progress = {'ownMessages', 'otherMessages', 'requiredMessages'};

  Future<ProfileRevealState> _state(String name, String id) async {
    final data = await _call(name, {'sessionId': id});
    if (data['requested'] is! bool ||
        data['revealed'] is! bool ||
        data.entries.any((e) => _progress.contains(e.key)
            ? e.value is! int
            : e.key != 'requested' && e.key != 'revealed'))
      throw const ProfileRevealFailure('invalidResponse');
    return ProfileRevealState(
        requested: data['requested'] as bool,
        revealed: data['revealed'] as bool,
        ownMessages: data['ownMessages'] as int? ?? 0,
        otherMessages: data['otherMessages'] as int? ?? 0,
        requiredMessages: data['requiredMessages'] as int? ?? 0);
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
      photos.add(base64Decode(photo['bytes'] as String));
    }
    return RevealedProfile(
        PublicProfile.fromFirestore(raw), List.unmodifiable(photos));
  }
}
