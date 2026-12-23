import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/profile/domain/profile_setup_draft.dart';
import 'package:nox/features/profile/domain/user_profile.dart';

void main() {
  group('minimum age', () {
    final today = DateTime(2026, 12, 15);

    test('ageOn counts full calendar years', () {
      expect(ageOn(DateTime.utc(2008, 12, 15), today), 18);
      expect(ageOn(DateTime.utc(2008, 12, 16), today), 17);
      expect(ageOn(DateTime.utc(2000, 1, 1), today), 26);
    });

    test(
        'isAdultBirthDate accepts the 18th birthday and rejects the day before',
        () {
      expect(isAdultBirthDate(DateTime.utc(2008, 12, 15), now: today), isTrue);
      expect(isAdultBirthDate(DateTime.utc(2008, 12, 16), now: today), isFalse);
      expect(isAdultBirthDate(null, now: today), isFalse);
    });

    test('draft keeps birth date across local persistence as a UTC date', () {
      final draft = ProfileSetupDraft(birthDate: DateTime.utc(1995, 6, 15));
      final restored = ProfileSetupDraft.fromJson(draft.toJson());
      expect(restored.birthDate, DateTime.utc(1995, 6, 15));
    });

    test('setup draft writes birth date and age to private and public profile',
        () {
      final draft = ProfileSetupDraft(birthDate: DateTime.utc(1995, 6, 15));
      final profile = UserProfile.fromSetupDraft('u1', draft);
      expect(profile.birthDate, DateTime.utc(1995, 6, 15));
      expect(profile.age, ageOn(DateTime.utc(1995, 6, 15), DateTime.now()));
      final public = PublicProfile.fromPrivateProfile(profile).toFirestore();
      expect(public['age'], profile.age);
      expect(public.containsKey('birthDate'), isFalse);
    });
  });
}
