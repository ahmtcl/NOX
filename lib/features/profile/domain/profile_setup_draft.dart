enum ProfileQuestion {
  personality,
  freeEvening,
  attraction,
  firstDate,
  conversation,
  lifeGoals,
  weekend,
  music,
  travel,
  connection,
}

class ProfileChoice {
  const ProfileChoice({required this.id, required this.emoji});

  final String id;
  final String emoji;
}

/// NOX is adults-only. Keep in sync with `isAdultBirthDate` in firestore.rules.
const minimumUserAge = 18;

/// Full years between [birthDate] and [now], counted on calendar dates.
int ageOn(DateTime birthDate, DateTime now) {
  var age = now.year - birthDate.year;
  if (now.month < birthDate.month ||
      (now.month == birthDate.month && now.day < birthDate.day)) {
    age--;
  }
  return age;
}

bool isAdultBirthDate(DateTime? birthDate, {DateTime? now}) =>
    birthDate != null &&
    ageOn(birthDate, now ?? DateTime.now()) >= minimumUserAge;

class ProfileSetupDraft {
  const ProfileSetupDraft({
    this.selections = const {},
    this.personalAnswer = '',
    this.birthDate,
  });

  final Map<ProfileQuestion, Set<String>> selections;
  final String personalAnswer;
  final DateTime? birthDate;

  Set<String> choicesFor(ProfileQuestion question) =>
      selections[question] ?? const <String>{};

  ProfileSetupDraft copyWith({
    Map<ProfileQuestion, Set<String>>? selections,
    String? personalAnswer,
    DateTime? birthDate,
  }) =>
      ProfileSetupDraft(
        selections: selections ?? this.selections,
        personalAnswer: personalAnswer ?? this.personalAnswer,
        birthDate: birthDate ?? this.birthDate,
      );

  Map<String, dynamic> toJson() => {
        'selections': {
          for (final entry in selections.entries)
            entry.key.name: entry.value.toList(),
        },
        'personalAnswer': personalAnswer,
        if (birthDate != null)
          'birthDate':
              '${birthDate!.year.toString().padLeft(4, '0')}-${birthDate!.month.toString().padLeft(2, '0')}-${birthDate!.day.toString().padLeft(2, '0')}',
      };

  factory ProfileSetupDraft.fromJson(Map<String, dynamic> json) {
    final rawSelections = json['selections'];
    final selections = <ProfileQuestion, Set<String>>{};
    if (rawSelections is Map) {
      for (final entry in rawSelections.entries) {
        final question = ProfileQuestion.values
            .where((item) => item.name == entry.key)
            .firstOrNull;
        if (question != null && entry.value is List) {
          selections[question] = entry.value.whereType<String>().toSet();
        }
      }
    }
    final rawBirthDate = json['birthDate'];
    final parsedBirthDate =
        rawBirthDate is String ? DateTime.tryParse(rawBirthDate) : null;
    return ProfileSetupDraft(
      selections: selections,
      personalAnswer: json['personalAnswer'] as String? ?? '',
      birthDate: parsedBirthDate == null
          ? null
          : DateTime.utc(parsedBirthDate.year, parsedBirthDate.month,
              parsedBirthDate.day),
    );
  }
}

extension FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}
