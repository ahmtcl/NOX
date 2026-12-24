/// Figures a member can stand behind until the reveal. Women pick from the
/// first list, men from the second. Keep in sync with functions/reveal.js and
/// `validAvatar` in firestore.rules.
const womanAvatars = [
  'womanBun', 'womanLong', 'womanBob', 'womanCurls', //
  'womanPonytail', 'womanFringe', 'womanWaves', 'womanScarf'
];
const manAvatars = [
  'manQuiff', 'manBeard', 'manShort', 'manCurls', //
  'manGlasses', 'manCap', 'manLong', 'manMoustache'
];
const memberAvatars = [...womanAvatars, ...manAvatars];

List<String> avatarsFor(String? gender) => switch (gender) {
      'woman' => womanAvatars,
      'man' => manAvatars,
      _ => memberAvatars,
    };

/// The chosen figure when it fits [gender], or a stable fitting one. The
/// server picks the same way, so members see what others see.
String avatarFor(String uid, String? chosen, String? gender) {
  final fitting = avatarsFor(gender);
  if (fitting.contains(chosen)) return chosen!;
  // FNV-1a, as in functions/reveal.js.
  var hash = 0x811c9dc5;
  for (final unit in uid.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return fitting[hash % fitting.length];
}
