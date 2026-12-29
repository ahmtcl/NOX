import '../../premium/domain/membership.dart';
import 'common_ground.dart';

/// How far around another city the server looks unless the member says so;
/// keep in step with functions/trip.js.
const tripDistanceKm = 100;

/// What a member narrows discovery to. Each plan adds filters; the server
/// applies only the ones the member's plan includes.
class DiscoveryFilter {
  const DiscoveryFilter(
      {this.distanceKm,
      this.minAge = youngest,
      this.maxAge = oldest,
      this.cities = const {},
      this.interests = const {},
      this.activeRecently = false,
      this.withPhoto = false,
      this.minCommon,
      this.conversationStyles = const {},
      this.lifeGoals = const {}});

  factory DiscoveryFilter.fromJson(Map<String, dynamic> json) {
    Set<String> set(String key) =>
        {...?(json[key] as List?)?.whereType<String>()};
    final low = (json['minAge'] as int? ?? youngest).clamp(youngest, oldest);
    return DiscoveryFilter(
        distanceKm: json['distanceKm'] as int?,
        minAge: low,
        maxAge: (json['maxAge'] as int? ?? oldest).clamp(low, oldest),
        cities: set('cities'),
        interests:
            set('interests').intersection(interestCategories.keys.toSet()),
        activeRecently: json['activeRecently'] == true,
        withPhoto: json['withPhoto'] == true,
        minCommon: json['minCommon'] as int?,
        conversationStyles: set('conversationStyles'),
        lifeGoals: set('lifeGoals'));
  }

  /// 80 is the open upper end; keep in step with functions/filters.js.
  static const youngest = 18, oldest = 80;

  /// 0 is the member's own city.
  final int? distanceKm;
  final int minAge, maxAge;
  final Set<String> cities, interests, conversationStyles, lifeGoals;
  final bool activeRecently, withPhoto;
  final int? minCommon;

  bool get _anyAge => minAge == youngest && maxAge == oldest;

  /// How many filters are on.
  int get count => [
        distanceKm != null,
        !_anyAge,
        cities.isNotEmpty,
        interests.isNotEmpty,
        activeRecently,
        withPhoto,
        minCommon != null,
        conversationStyles.isNotEmpty,
        lifeGoals.isNotEmpty,
      ].where((on) => on).length;

  /// Only what [plan] includes, as the server will apply it.
  DiscoveryFilter within(MembershipPlan plan) => switch (plan) {
        MembershipPlan.free => DiscoveryFilter(distanceKm: distanceKm),
        MembershipPlan.basic => DiscoveryFilter(
            distanceKm: distanceKm,
            minAge: minAge,
            maxAge: maxAge,
            cities: cities,
            interests: interests),
        MembershipPlan.deluxe => this,
      };

  /// A null [distanceKm] or [minCommon] clears it, so both are callbacks.
  DiscoveryFilter copyWith(
          {int? Function()? distanceKm,
          int? minAge,
          int? maxAge,
          Set<String>? cities,
          Set<String>? interests,
          bool? activeRecently,
          bool? withPhoto,
          int? Function()? minCommon,
          Set<String>? conversationStyles,
          Set<String>? lifeGoals}) =>
      DiscoveryFilter(
          distanceKm: distanceKm == null ? this.distanceKm : distanceKm(),
          minAge: minAge ?? this.minAge,
          maxAge: maxAge ?? this.maxAge,
          cities: cities ?? this.cities,
          interests: interests ?? this.interests,
          activeRecently: activeRecently ?? this.activeRecently,
          withPhoto: withPhoto ?? this.withPhoto,
          minCommon: minCommon == null ? this.minCommon : minCommon(),
          conversationStyles: conversationStyles ?? this.conversationStyles,
          lifeGoals: lifeGoals ?? this.lifeGoals);

  Map<String, Object> toJson() => {
        if (distanceKm != null) 'distanceKm': distanceKm!,
        if (!_anyAge) ...{'minAge': minAge, 'maxAge': maxAge},
        if (cities.isNotEmpty) 'cities': cities.toList(),
        if (interests.isNotEmpty) 'interests': interests.toList(),
        if (activeRecently) 'activeRecently': true,
        if (withPhoto) 'withPhoto': true,
        if (minCommon != null) 'minCommon': minCommon!,
        if (conversationStyles.isNotEmpty)
          'conversationStyles': conversationStyles.toList(),
        if (lifeGoals.isNotEmpty) 'lifeGoals': lifeGoals.toList(),
      };

  /// The server knows answers, not the categories built from them.
  Map<String, Object> toRequest() => {
        ...toJson(),
        if (interests.isNotEmpty)
          'interests': {
            for (final name in interests) ...?interestCategories[name]
          }.toList(),
      };
}
