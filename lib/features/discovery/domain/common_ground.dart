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
  'Seyahat': {
    'travelGoal',
    'cityBreak',
    'roadTrip',
    'beach',
    'camping',
    'backpack',
    'livingAbroad',
    'shortTrip'
  },
  'Sanat': {
    'museum',
    'creative',
    'culture',
    'drawing',
    'exhibition',
    'theatre',
    'creating'
  },
  'Müzik': {
    'music',
    'concert',
    'indie',
    'jazz',
    'electronic',
    'instrument',
    'festivalTrip'
  },
  'Doğa': {'nature', 'walkDate', 'hikeDate', 'gardening', 'camping'},
  'Film': {'series', 'film', 'cinema', 'filmsAndBooks'},
  'Kitap': {'book', 'stories', 'bookshop', 'filmsAndBooks', 'writing'},
  'Spor': {
    'activity',
    'adventurous',
    'sport',
    'sportWeekend',
    'bikeRide',
    'health'
  },
  'Yemek': {
    'dinner',
    'coffee',
    'cooking',
    'cookTogether',
    'foodTrip',
    'streetFood'
  },
};
