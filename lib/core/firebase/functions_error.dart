import 'package:cloud_functions/cloud_functions.dart';

extension FunctionsErrorCode on FirebaseFunctionsException {
  /// The Android plugin lowercases codes in the phone's language, so a Turkish
  /// phone reports `permıssıon-denıed`. Compare against this instead of `code`.
  String get plainCode => code.replaceAll('\u0131', 'i');
}
