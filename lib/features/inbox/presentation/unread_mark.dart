import 'package:flutter/material.dart';

import '../../../core/theme/nox_theme.dart';

/// A small count of new things, silent at zero.
class UnreadMark extends StatelessWidget {
  const UnreadMark(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => count < 1
      ? const SizedBox()
      : Container(
          constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: const ShapeDecoration(
              color: NoxPalette.lime,
              shape: StadiumBorder(
                  side: BorderSide(color: NoxPalette.ground, width: 2))),
          child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(count > 9 ? '9+' : '$count',
                  style: NoxType.style(800,
                      size: 12, height: 1.3, color: NoxPalette.ground))));
}
