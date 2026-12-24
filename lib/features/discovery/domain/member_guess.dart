import '../../profile/domain/profile_setup_catalog.dart';
import '../../profile/domain/profile_setup_draft.dart';
import '../../profile/domain/user_profile.dart';
import 'anonymous_alias.dart';
import 'public_profile.dart';

/// Setup answers strangers may see, by the question they belong to.
Map<ProfileQuestion, List<String>> publicAnswers(PublicProfile p) => {
      ProfileQuestion.firstDate: p.datePreferences ?? const [],
      ProfileQuestion.freeEvening: p.freeTimePreferences ?? const [],
      ProfileQuestion.travel: p.travelStyles ?? const [],
      ProfileQuestion.music: p.musicPreferences ?? const [],
      ProfileQuestion.conversation: p.conversationStyles ?? const [],
      ProfileQuestion.lifeGoals: p.lifeGoals ?? const [],
      ProfileQuestion.connection: p.connectionValues ?? const [],
      ProfileQuestion.personality: p.personalityTraits ?? const [],
    };

/// A question a member's character asks about them. Exactly one of the three
/// [options] is something the member really chose.
class MemberGuess {
  const MemberGuess(this.question, this.options, this.answer);
  final ProfileQuestion question;
  final List<String> options;
  final String answer;
}

/// The same member always asks the same question. Null when their answers
/// leave nothing to guess.
MemberGuess? guessAbout(PublicProfile other) {
  final possible = guessesAbout(other);
  return possible.isEmpty ? null : possible[_seedOf(other) % possible.length];
}

int _seedOf(PublicProfile other) {
  final (tone, motif) = anonymousMark(other.uid);
  return tone * 16 + motif;
}

/// Every question whose answer can be guessed, one for each part of a profile.
List<MemberGuess> guessesAbout(PublicProfile other) {
  final seed = _seedOf(other);
  final answers = publicAnswers(other);
  final possible = <MemberGuess>[];
  for (final step in profileQuestions) {
    final chosen = answers[step.question] ?? const <String>[];
    // Without a sentence the card already spells the personality out.
    if (step.question == ProfileQuestion.personality &&
        (other.sentence?.trim() ?? '').isEmpty) {
      continue;
    }
    final ids = [for (final choice in step.choices) choice.id];
    final right = ids.where(chosen.contains).toList();
    final wrong = ids.where((id) => !chosen.contains(id)).toList();
    if (right.isEmpty || wrong.length < 2) continue;
    final answer = right[seed % right.length];
    final first = seed % wrong.length;
    final options = [wrong[first], wrong[(first + 1) % wrong.length]]
      ..insert(seed % 3, answer);
    possible.add(MemberGuess(step.question, options, answer));
  }
  return possible;
}

/// What two people share and where they differ, from their own answers only.
class SwipeReasons {
  const SwipeReasons({this.together, this.apart});
  final (ProfileQuestion question, String answer)? together;
  final (ProfileQuestion question, String mine, String theirs)? apart;
}

/// Answers other than [guess] come first, so the card tells something new.
SwipeReasons swipeReasons(UserProfile? mine, PublicProfile other,
    [MemberGuess? guess]) {
  if (mine == null) return const SwipeReasons();
  final own = publicAnswers(PublicProfile.fromPrivateProfile(mine));
  final theirs = publicAnswers(other);
  final questions = [
    ...theirs.keys.where((question) => question != guess?.question),
    if (guess != null) guess.question,
  ];
  (ProfileQuestion, String)? together;
  (ProfileQuestion, String, String)? apart;
  for (final question in questions) {
    final a = own[question]!, b = theirs[question]!;
    if (a.isEmpty || b.isEmpty) continue;
    final shared = b.where(a.contains);
    if (shared.isNotEmpty) {
      together ??= (question, shared.first);
    } else {
      apart ??= (question, a.first, b.first);
    }
  }
  return SwipeReasons(together: together, apart: apart);
}
