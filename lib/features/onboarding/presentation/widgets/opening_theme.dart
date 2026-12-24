import 'package:flutter/material.dart';

import '../../../../core/theme/nox_theme.dart';

/// Pins a page to the NOX look whatever the surrounding theme is.
class OpeningTheme extends StatelessWidget {
  const OpeningTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Theme(data: NoxTheme.dark, child: child);
}
