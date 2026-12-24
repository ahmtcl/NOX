import 'package:flutter/material.dart';

import '../../../core/widgets/nox_avatar.dart';
import '../../../core/widgets/nox_emblem.dart';
import '../../../core/widgets/nox_poster.dart';
import '../../../core/localization/app_localizations.dart';
import '../domain/anonymous_alias.dart';
import '../domain/public_profile.dart';

/// What stands on a member's card. Someone who has not written a sentence yet
/// is introduced by the answers discovery already shares.
String memberPosterText(AppLocalizations l, PublicProfile profile) {
  final sentence = profile.sentence?.trim() ?? '';
  if (sentence.isNotEmpty) return sentence;
  final traits = (profile.personalityTraits ?? const [])
      .take(3)
      .map((id) => '${l.profileOption(id)}.')
      .join(' ');
  return traits.isEmpty
      ? '${anonymousAlias(profile.uid, turkish: l.isTurkish)}.'
      : traits;
}

/// The face of a card: the character, with the member's sentence under it.
class MemberFace extends StatelessWidget {
  const MemberFace(
      {super.key,
      required this.uid,
      required this.avatar,
      required this.text,
      this.gaze = 0,
      this.guessed,
      this.live = false});
  final String uid, text;
  final String? avatar;
  final double gaze;
  final bool? guessed;

  /// Whether the character moves; the waiting card stays still.
  final bool live;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
            flex: 5,
            child: live
                ? NoxLiveAvatar(
                    uid: uid, avatar: avatar, gaze: gaze, guessed: guessed)
                : NoxAvatar(uid: uid, avatar: avatar, gaze: gaze)),
        const SizedBox(height: 18),
        Expanded(
            flex: 3,
            child: NoxPoster(text,
                tone: noxToneOf(uid), alignment: Alignment.bottomLeft)),
      ]);
}
