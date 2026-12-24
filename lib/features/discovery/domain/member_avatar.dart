import 'anonymous_alias.dart';

/// Characters a member can stand behind until the reveal. Keep in sync with
/// `avatars` in functions/reveal.js and `validAvatar` in firestore.rules.
const memberAvatars = [
  'cloud', 'star', 'moon', 'sun', 'ghost', 'cat', //
  'owl', 'mushroom', 'cactus', 'robot', 'frog', 'flame'
];

/// The chosen character, or a stable one for members who have not chosen.
String avatarOf(String uid, String? chosen) {
  if (chosen != null && memberAvatars.contains(chosen)) return chosen;
  final (tone, motif) = anonymousMark(uid);
  return memberAvatars[(tone * 7 + motif) % memberAvatars.length];
}
