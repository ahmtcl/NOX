import 'package:flutter/material.dart';

import '../../../core/theme/nox_theme.dart';

/// One-of-many choice shared by profile setup, editing and preferences.
class ProfileOptionChips extends StatelessWidget {
  const ProfileOptionChips(
      {super.key,
      required this.options,
      required this.selected,
      required this.label,
      required this.onSelected});
  final List<String> options;
  final String? selected;
  final String Function(String id) label;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 6, children: [
        for (final option in options)
          ChoiceChip(
              labelStyle: NoxType.style(600,
                  size: 15,
                  color:
                      option == selected ? NoxPalette.ground : NoxPalette.text),
              label: Text(label(option)),
              selected: option == selected,
              onSelected:
                  onSelected == null ? null : (_) => onSelected!(option)),
      ]);
}
