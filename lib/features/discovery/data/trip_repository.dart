import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/cities.dart';

/// Another city a member discovers for a while, by its id in [turkishCities].
typedef Trip = ({String city, DateTime until});

Trip? tripFromFirestore(Map<String, dynamic>? data) {
  final value = data?['trip'];
  if (value is! Map) return null;
  final city = value['city'], until = value['until'];
  return turkishCities.containsKey(city) && until is Timestamp
      ? (city: city as String, until: until.toDate())
      : null;
}

/// `premiumRequired`, `sameCity` or `failed`.
class TripFailure implements Exception {
  const TripFailure(this.code);
  final String code;
}

abstract interface class TripRepository {
  Stream<Trip?> watch(String uid);

  /// Null goes back to the member's own city.
  Future<void> set(String? city);
}

class FirestoreTripRepository implements TripRepository {
  @override
  Stream<Trip?> watch(String uid) => FirebaseFirestore.instance
      .doc('publicProfiles/$uid')
      .snapshots()
      .map((doc) => tripFromFirestore(doc.data()));

  @override
  Future<void> set(String? city) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('setTrip')
          .call<Object?>({'city': city});
    } on FirebaseFunctionsException catch (error) {
      final details = error.details;
      throw TripFailure(details is Map && details['reason'] is String
          ? details['reason'] as String
          : 'failed');
    }
  }
}
