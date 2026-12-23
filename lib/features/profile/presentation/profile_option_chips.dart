import 'package:flutter/material.dart';

import '../../splash/presentation/welcome_page.dart';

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
              backgroundColor: WelcomePage.cream,
              disabledColor: WelcomePage.cream,
              selectedColor: const Color(0xFFEDE9F1),
              checkmarkColor: WelcomePage.navy,
              labelStyle: const TextStyle(color: WelcomePage.navy),
              side: BorderSide(
                  color: option == selected
                      ? WelcomePage.navy
                      : const Color(0xFFE5DAD3)),
              shape: const StadiumBorder(),
              label: Text(label(option)),
              selected: option == selected,
              onSelected:
                  onSelected == null ? null : (_) => onSelected!(option)),
      ]);
}
