import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/domain/member_guess.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/profile/domain/profile_setup_catalog.dart';
import 'package:nox/features/profile/domain/profile_setup_draft.dart';
import 'package:nox/features/profile/domain/user_profile.dart';

void main() {
  test('every question has exactly one true answer and never changes', () {
    final asked = <ProfileQuestion>{};
    final places = <int>{};
    for (var i = 0; i < 300; i++) {
      final other = PublicProfile(
          uid: 'member-$i',
          sentence: 'Bir söz.',
          personalityTraits: const ['curious', 'kind', 'calm'],
          freeTimePreferences: const ['book', 'music'],
          datePreferences: const ['coffee'],
          travelStyles: const ['beach']);
      final guess = guessAbout(other)!;
      final chosen = publicAnswers(other)[guess.question]!;
      expect(guess.options.toSet(), hasLength(3));
      expect(guess.options.where(chosen.contains), [guess.answer]);
      expect(guessAbout(other)!.options, guess.options);
      asked.add(guess.question);
      places.add(guess.options.indexOf(guess.answer));
    }
    expect(asked, hasLength(4));
    expect(places, {0, 1, 2});
  });

  test('nothing is asked without enough answers', () {
    expect(guessAbout(const PublicProfile(uid: 'a')), isNull);
    // All but one of the options leave a single wrong one.
    expect(
        guessAbout(PublicProfile(uid: 'a', datePreferences: [
          for (final choice in profileQuestions
              .firstWhere((q) => q.question == ProfileQuestion.firstDate)
              .choices
              .skip(1))
            choice.id
        ])),
        isNull);
    expect(guessAbout(const PublicProfile(uid: 'a', datePreferences: ['old'])),
        isNull);
    // These traits already stand on a card without a sentence.
    expect(
        guessAbout(
            const PublicProfile(uid: 'a', personalityTraits: ['curious'])),
        isNull);
  });

  test('reasons come only from what both people answered', () {
    const mine = UserProfile(
        uid: 'me',
        datePreferences: ['coffee', 'museum'],
        freeTimePreferences: ['book'],
        travelStyles: ['beach']);
    const other = PublicProfile(
        uid: 'o',
        datePreferences: ['museum'],
        freeTimePreferences: ['game'],
        musicPreferences: ['jazz']);
    final reasons = swipeReasons(mine, other);
    expect(reasons.together, (ProfileQuestion.firstDate, 'museum'));
    expect(reasons.apart, (ProfileQuestion.freeEvening, 'book', 'game'));

    final none = swipeReasons(mine, const PublicProfile(uid: 'o'));
    expect(none.together, isNull);
    expect(none.apart, isNull);
    expect(swipeReasons(null, other).together, isNull);
  });
}
