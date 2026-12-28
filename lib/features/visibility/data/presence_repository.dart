import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

/// How a member can be found; the names are those of the server.
enum PresenceMode { open, incognito, away }

class Presence {
  const Presence(this.mode, {this.until, this.back = PresenceMode.open});
  final PresenceMode mode;

  /// When a break ends by itself; null until the member comes back.
  final DateTime? until;

  /// What a break returns to: whoever was incognito stays incognito.
  final PresenceMode back;

  /// A break that is over counts as what was before it, as on the server.
  PresenceMode modeAt(DateTime now) =>
      mode == PresenceMode.away && !(until?.isAfter(now) ?? true) ? back : mode;

  factory Presence.fromFirestore(Map<String, dynamic>? data) {
    // Switched off by an older app: a break without an end.
    if (data?['discoveryEnabled'] == false) {
      return const Presence(PresenceMode.away);
    }
    final value = data?['visibility'];
    if (value is! Map) return const Presence(PresenceMode.open);
    final until = value['until'];
    return Presence(
        PresenceMode.values.asNameMap()[value['mode']] ?? PresenceMode.open,
        until: until is Timestamp ? until.toDate() : null,
        back: value['back'] == PresenceMode.incognito.name
            ? PresenceMode.incognito
            : PresenceMode.open);
  }
}

/// `premiumRequired`: incognito without Deluxe. `incomplete`: no birth date.
class PresenceFailure implements Exception {
  const PresenceFailure(this.code);
  final String code;
}

abstract interface class PresenceRepository {
  Stream<Presence> watch(String uid);
  Future<void> set(PresenceMode mode, {int? days});

  /// Ends a break and returns to what was chosen before it.
  Future<void> comeBack();
}

class FirestorePresenceRepository implements PresenceRepository {
  @override
  Stream<Presence> watch(String uid) => FirebaseFirestore.instance
      .doc('publicProfiles/$uid')
      .snapshots()
      .map((doc) => Presence.fromFirestore(doc.data()));

  @override
  Future<void> set(PresenceMode mode, {int? days}) =>
      _call({'mode': mode.name, if (days != null) 'days': days});

  @override
  Future<void> comeBack() => _call({'mode': 'back'});

  Future<void> _call(Map<String, Object> data) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('setVisibility')
          .call<Object?>(data);
    } on FirebaseFunctionsException catch (error) {
      final details = error.details;
      throw PresenceFailure(details is Map && details['reason'] is String
          ? details['reason'] as String
          : 'failed');
    }
  }
}
