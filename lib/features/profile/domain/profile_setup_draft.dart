import '../../discovery/domain/member_sentence.dart';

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

/// Stored ids. Keep in sync with `validIdentity` and `validPreferences` in
/// firestore.rules and `wants` in functions/reveal.js.
const profileGenders = ['woman', 'man', 'nonbinary'];
const genderPreferences = ['woman', 'man', 'everyone'];
const maximumNameLength = 40;
const maximumCityLength = 60;
const maximumBioLength = 500;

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
    this.sentence = '',
    this.avatar,
    this.birthDate,
    this.displayName = '',
    this.city = '',
    this.bio = '',
    this.gender,
    this.preferredGender = 'everyone',
    this.photoInDiscovery,
  });

  final Map<ProfileQuestion, Set<String>> selections;
  final String personalAnswer;

  /// The line everyone will read on the member's card.
  final String sentence;
  final String? avatar;
  final DateTime? birthDate;
  final String displayName, city, bio, preferredGender;
  final String? gender;

  /// Asked during setup; null until answered, which counts as no.
  final bool? photoInDiscovery;

  bool get hasIdentity =>
      displayName.trim().isNotEmpty &&
      !sentenceHasContact(displayName) &&
      profileGenders.contains(gender) &&
      isAdultBirthDate(birthDate);

  Set<String> choicesFor(ProfileQuestion question) =>
      selections[question] ?? const <String>{};

  ProfileSetupDraft copyWith({
    Map<ProfileQuestion, Set<String>>? selections,
    String? personalAnswer,
    String? sentence,
    String? avatar,
    DateTime? birthDate,
    String? displayName,
    String? city,
    String? bio,
    String? gender,
    String? preferredGender,
    bool? photoInDiscovery,
  }) =>
      ProfileSetupDraft(
        selections: selections ?? this.selections,
        personalAnswer: personalAnswer ?? this.personalAnswer,
        sentence: sentence ?? this.sentence,
        avatar: avatar ?? this.avatar,
        birthDate: birthDate ?? this.birthDate,
        displayName: displayName ?? this.displayName,
        city: city ?? this.city,
        bio: bio ?? this.bio,
        gender: gender ?? this.gender,
        preferredGender: preferredGender ?? this.preferredGender,
        photoInDiscovery: photoInDiscovery ?? this.photoInDiscovery,
      );

  Map<String, dynamic> toJson() => {
        'selections': {
          for (final entry in selections.entries)
            entry.key.name: entry.value.toList(),
        },
        'personalAnswer': personalAnswer,
        'sentence': sentence,
        if (avatar != null) 'avatar': avatar,
        'displayName': displayName,
        'city': city,
        'bio': bio,
        if (gender != null) 'gender': gender,
        'preferredGender': preferredGender,
        if (photoInDiscovery != null) 'photoInDiscovery': photoInDiscovery,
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
      sentence: json['sentence'] as String? ?? '',
      avatar: json['avatar'] as String?,
      displayName: json['displayName'] as String? ?? '',
      city: json['city'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      gender: profileGenders.contains(json['gender'])
          ? json['gender'] as String
          : null,
      preferredGender: genderPreferences.contains(json['preferredGender'])
          ? json['preferredGender'] as String
          : 'everyone',
      photoInDiscovery: json['photoInDiscovery'] as bool?,
      birthDate: parsedBirthDate == null
          ? null
          : DateTime.utc(
              parsedBirthDate.year, parsedBirthDate.month, parsedBirthDate.day),
    );
  }
}

extension FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}
