import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

/// How much of someone's photo the viewer's guesses have cleared.
enum PhotoClarity { frosted, half, clear }

class DiscoveryPhoto {
  const DiscoveryPhoto(
      {required this.clarity,
      required this.bytes,
      this.missed = const [],
      this.first = false});
  final PhotoClarity clarity;
  final Uint8List bytes;

  /// Wrong options, in the order they were tried.
  final List<String> missed;

  /// Whether the very first guess was right.
  final bool first;
  bool get open => clarity == PhotoClarity.clear;
}

/// The server decides how clear a photo is and sends no more than that.
abstract interface class DiscoveryPhotoApi {
  Future<DiscoveryPhoto> look(String uid);
  Future<DiscoveryPhoto> guess(String uid, String question, String option);

  /// Only for members whose answers leave nothing to guess.
  Future<DiscoveryPhoto> open(String uid);
}

class CallableDiscoveryPhotoApi implements DiscoveryPhotoApi {
  CallableDiscoveryPhotoApi(
      {Future<Object?> Function(Map<String, dynamic>)? invoke})
      : _invoke = invoke;
  final Future<Object?> Function(Map<String, dynamic>)? _invoke;

  Future<DiscoveryPhoto> _call(Map<String, dynamic> data) async {
    final raw = _invoke != null
        ? await _invoke(data)
        : (await FirebaseFunctions.instanceFor(region: 'europe-west1')
                .httpsCallable('getDiscoveryPhoto')
                .call<Object?>(data))
            .data;
    final reply = Map<String, dynamic>.from(raw as Map);
    return DiscoveryPhoto(
        clarity: PhotoClarity.values.byName(reply['level'] as String),
        bytes: base64Decode(reply['bytes'] as String),
        missed: (reply['missed'] as List).cast<String>(),
        first: reply['first'] == true);
  }

  @override
  Future<DiscoveryPhoto> look(String uid) => _call({'uid': uid});
  @override
  Future<DiscoveryPhoto> guess(String uid, String question, String option) =>
      _call({'uid': uid, 'question': question, 'option': option});
  @override
  Future<DiscoveryPhoto> open(String uid) => _call({'uid': uid, 'open': true});
}
