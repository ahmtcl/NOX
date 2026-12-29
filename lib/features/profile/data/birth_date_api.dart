import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tells the server which birth date was given. For someone under 18 it closes
/// the account until that birthday; the standing page then appears by itself.
abstract interface class BirthDateApi {
  Future<bool> declareAdult(DateTime birthDate);
}

class FirebaseBirthDateApi implements BirthDateApi {
  @override
  Future<bool> declareAdult(DateTime birthDate) async {
    final result = await FirebaseFunctions.instanceFor(region: 'europe-west1')
        .httpsCallable('declareBirthDate')
        .call<Object?>(<String, dynamic>{
      'birthDate': birthDate.toIso8601String().substring(0, 10)
    });
    final data = result.data;
    return data is Map && data['adult'] == true;
  }
}

final birthDateApiProvider =
    Provider<BirthDateApi>((ref) => FirebaseBirthDateApi());
