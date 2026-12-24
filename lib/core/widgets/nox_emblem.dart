import 'package:flutter/material.dart';

import '../../features/discovery/domain/anonymous_alias.dart';
import '../theme/nox_theme.dart';
import 'nox_avatar.dart';

/// The colour a member keeps everywhere, from discovery to the reveal.
NoxTone noxToneOf(String uid) =>
    NoxTone.all[anonymousMark(uid).$1 % NoxTone.all.length];

/// A member before the reveal: their character in a circle. It is never a
/// blurred or hidden photo.
class NoxEmblem extends StatelessWidget {
  const NoxEmblem(
      {super.key,
      required this.uid,
      this.avatar,
      this.size = 56,
      this.inverse = false});
  final String uid;
  final String? avatar;
  final double size;

  /// For use on a slab that already has the member's colour.
  final bool inverse;

  @override
  Widget build(BuildContext context) {
    final tone = noxToneOf(uid);
    return Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * .16),
        decoration: BoxDecoration(
            color: inverse ? tone.ink.withValues(alpha: .14) : tone.slab,
            shape: BoxShape.circle),
        child: NoxAvatar(uid: uid, avatar: avatar));
  }
}
