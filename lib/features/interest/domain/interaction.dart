enum InteractionType { pass, like, specialInterest }

enum SpecialInterestReason {
  personality,
  humor,
  music,
  lifestyle,
  profileEnergy,
  overall
}

class Interaction {
  const Interaction(
      {required this.fromUid,
      required this.toUid,
      required this.type,
      this.reason,
      this.guessedFirst = false});
  final String fromUid, toUid;
  final InteractionType type;
  final SpecialInterestReason? reason;

  /// Incoming only, from the server: they guessed right on the first try.
  final bool guessedFirst;
  String get id => '${fromUid}_$toUid';
  bool get isValid =>
      fromUid.isNotEmpty &&
      toUid.isNotEmpty &&
      fromUid != toUid &&
      (type == InteractionType.specialInterest
          ? reason != null
          : reason == null);
  Map<String, Object?> toFirestore() => {
        'fromUid': fromUid,
        'toUid': toUid,
        'type': type.name,
        if (reason != null) 'specialInterestReason': reason!.name
      };
}
