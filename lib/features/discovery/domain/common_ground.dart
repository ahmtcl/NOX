import '../../profile/domain/user_profile.dart';
import 'public_profile.dart';

List<List<String>?> _answers(PublicProfile p) => [
      p.personalityTraits,
      p.freeTimePreferences,
      p.datePreferences,
      p.conversationStyles,
      p.lifeGoals,
      p.musicPreferences,
      p.travelStyles,
      p.connectionValues,
    ];

/// Option ids both people chose for the same question.
List<String> commonGround(UserProfile? mine, PublicProfile other) {
  if (mine == null) return const [];
  final own = _answers(PublicProfile.fromPrivateProfile(mine));
  final theirs = _answers(other);
  return [
    for (var i = 0; i < own.length; i++)
      ...?theirs[i]?.where((id) => own[i]?.contains(id) ?? false),
  ];
}

/// Interest categories and the setup answers that express them.
const interestCategories = <String, Set<String>>{
  'Seyahat': {'travelGoal', 'cityBreak', 'roadTrip', 'beach'},
  'Sanat': {'museum', 'creative', 'culture'},
  'Müzik': {'music', 'concert', 'indie', 'jazz', 'electronic'},
  'Doğa': {'nature', 'walkDate'},
  'Film': {'series'},
  'Kitap': {'book', 'stories'},
  'Spor': {'activity', 'adventurous'},
  'Yemek': {'dinner', 'coffee'},
};

bool hasInterest(PublicProfile profile, String category) {
  final wanted = interestCategories[category] ?? const <String>{};
  return _answers(profile)
      .any((answers) => answers?.any(wanted.contains) ?? false);
}
