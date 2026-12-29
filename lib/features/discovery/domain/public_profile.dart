import 'package:cloud_firestore/cloud_firestore.dart';

import '../../profile/domain/profile_setup_draft.dart';
import '../../profile/domain/user_profile.dart';
import 'anonymous_alias.dart';
import 'cities.dart';
import 'member_sentence.dart';

class PublicProfile {
  const PublicProfile(
      {required this.uid,
      this.displayName,
      this.age,
      this.city,
      this.trip,
      this.bio,
      this.sentence,
      this.avatar,
      this.photoUrls,
      this.personalityTraits,
      this.freeTimePreferences,
      this.datePreferences,
      this.conversationStyles,
      this.lifeGoals,
      this.musicPreferences,
      this.travelStyles,
      this.connectionValues,
      this.attractionPreferences,
      this.weekendStyles,
      this.away = false,
      this.discoveryEnabled = true,
      this.boosted = false,
      this.photo = false,
      this.verified = false,
      this.updatedAt});
  final String uid;

  /// The real name, or a stable nickname for members who never gave one.
  String nameOr(bool turkish) {
    final name = displayName?.trim() ?? '';
    return name.isEmpty ? anonymousAlias(uid, turkish: turkish) : name;
  }

  final String? displayName, city, bio;

  /// Name of the city this member is headed to, sent only while it lasts.
  final String? trip;

  /// The own city and, next to it, where they are headed.
  String? placeOr(bool turkish) {
    final going = trip == null
        ? null
        : turkish
            ? 'Yakında ${inCity(trip!)}'
            : 'Soon in $trip';
    final parts = [
      if (city?.isNotEmpty == true) city!,
      if (going != null) going
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// The member's own words, shown to everyone in discovery.
  final String? sentence;

  /// Figure shown instead of a face; the server always sends a fitting one.
  final String? avatar;
  final int? age;
  final List<String>? photoUrls,
      personalityTraits,
      freeTimePreferences,
      datePreferences,
      conversationStyles,
      lifeGoals,
      musicPreferences,
      travelStyles,
      connectionValues,
      attractionPreferences,
      weekendStyles;
  final bool discoveryEnabled;

  /// Set by the server while this member's boost lasts.
  final bool boosted;

  /// Whether this member lets strangers guess their way to one photo.
  final bool photo;

  /// Set by the server while the first photo is one that was compared with a
  /// selfie of this member.
  final bool verified;

  /// Only told about a match: they are taking a break.
  final bool away;
  final DateTime? updatedAt;
  factory PublicProfile.fromPrivateProfile(UserProfile profile,
          {bool discoveryEnabled = true}) =>
      PublicProfile(
          uid: profile.uid,
          displayName: profile.displayName,
          age: profile.birthDate == null
              ? profile.age
              : _age(profile.birthDate!),
          city: profile.city,
          bio: profile.bio ?? profile.personalAnswer,
          // Empty rather than missing, so clearing it also clears the card.
          sentence: _shareable(profile.sentence),
          avatar: profile.avatar,
          photoUrls: profile.photoUrls,
          personalityTraits: profile.personalityTraits,
          freeTimePreferences: profile.freeTimePreferences,
          datePreferences: profile.datePreferences,
          conversationStyles: profile.conversationStyles,
          lifeGoals: profile.lifeGoals,
          musicPreferences: profile.musicPreferences,
          travelStyles: profile.travelStyles,
          connectionValues: profile.connectionValues,
          discoveryEnabled: discoveryEnabled);
  Map<String, Object?> toFirestore() => {
        'uid': uid,
        if (displayName != null) 'displayName': displayName,
        if (age != null) 'age': age,
        if (city != null) 'city': city,
        if (bio != null) 'bio': bio,
        if (sentence != null) 'sentence': sentence,
        if (avatar != null) 'avatar': avatar,
        if (photoUrls != null) 'photoUrls': photoUrls,
        if (personalityTraits != null) 'personalityTraits': personalityTraits,
        if (freeTimePreferences != null)
          'freeTimePreferences': freeTimePreferences,
        if (datePreferences != null) 'datePreferences': datePreferences,
        if (conversationStyles != null)
          'conversationStyles': conversationStyles,
        if (lifeGoals != null) 'lifeGoals': lifeGoals,
        if (musicPreferences != null) 'musicPreferences': musicPreferences,
        if (travelStyles != null) 'travelStyles': travelStyles,
        if (connectionValues != null) 'connectionValues': connectionValues,
        'discoveryEnabled': discoveryEnabled
      };
  factory PublicProfile.fromFirestore(Map<String, dynamic> data) =>
      PublicProfile(
          uid: data['uid'] as String,
          displayName: data['displayName'] as String?,
          age: data['age'] as int?,
          city: data['city'] as String?,
          trip: turkishCities[data['trip']],
          bio: data['bio'] as String?,
          sentence: data['sentence'] as String?,
          avatar: data['avatar'] as String?,
          photoUrls: _strings(data['photoUrls']),
          personalityTraits: _strings(data['personalityTraits']),
          freeTimePreferences: _strings(data['freeTimePreferences']),
          datePreferences: _strings(data['datePreferences']),
          conversationStyles: _strings(data['conversationStyles']),
          lifeGoals: _strings(data['lifeGoals']),
          musicPreferences: _strings(data['musicPreferences']),
          travelStyles: _strings(data['travelStyles']),
          connectionValues: _strings(data['connectionValues']),
          attractionPreferences: _strings(data['attractionPreferences']),
          weekendStyles: _strings(data['weekendStyles']),
          discoveryEnabled: data['discoveryEnabled'] as bool? ?? false,
          boosted: data['boosted'] == true,
          photo: data['photo'] == true,
          verified: data['verified'] == true,
          away: data['away'] == true,
          updatedAt: data['updatedAt'] is Timestamp
              ? (data['updatedAt'] as Timestamp).toDate()
              : null);
}

String _shareable(String? text) {
  final sentence = (text ?? '').trim();
  return sentence.length > maximumSentenceLength || sentenceHasContact(sentence)
      ? ''
      : sentence;
}

int _age(DateTime birthDate) => ageOn(birthDate, DateTime.now());

List<String>? _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : null;
