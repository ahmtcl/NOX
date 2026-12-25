import 'package:cloud_functions/cloud_functions.dart';

/// How the server judged a photo. Only [ok] is shown in discovery; [noFace]
/// waits for the mutual reveal and the others are shown to nobody.
enum PhotoCheck { ok, noFace, review, rejected, pending }

abstract interface class PhotoCheckApi {
  /// The signed-in member's own photos, in profile order.
  Future<List<PhotoCheck>> own();
}

class CallablePhotoCheckApi implements PhotoCheckApi {
  CallablePhotoCheckApi({Future<Object?> Function()? invoke})
      : _invoke = invoke;
  final Future<Object?> Function()? _invoke;

  @override
  Future<List<PhotoCheck>> own() async {
    final raw = _invoke != null
        ? await _invoke()
        : (await FirebaseFunctions.instanceFor(region: 'europe-west1')
                .httpsCallable('getPhotoChecks')
                .call<Object?>(const <String, dynamic>{}))
            .data;
    return [
      for (final check in (raw as Map)['checks'] as List)
        PhotoCheck.values.byName(check as String)
    ];
  }
}
