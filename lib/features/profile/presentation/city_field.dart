import 'package:flutter/material.dart';

import '../../../core/theme/nox_theme.dart';
import '../../discovery/domain/cities.dart';

/// A city field that offers the 81 provinces while typing. Other places can be
/// typed too; only the distance filter needs a known one.
class CityField extends StatefulWidget {
  const CityField(
      {super.key,
      required this.controller,
      required this.label,
      required this.maxLength,
      this.enabled = true,
      this.onChanged});
  final TextEditingController controller;
  final String label;
  final int maxLength;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  State<CityField> createState() => _CityFieldState();
}

class _CityFieldState extends State<CityField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, box) => RawAutocomplete<String>(
          textEditingController: widget.controller,
          focusNode: _focus,
          optionsBuilder: (value) => citiesMatching(value.text)
              .where((name) => name != value.text)
              .take(4),
          onSelected: (name) => widget.onChanged?.call(name),
          fieldViewBuilder: (_, controller, focus, __) => TextFormField(
              controller: controller,
              focusNode: focus,
              enabled: widget.enabled,
              maxLength: widget.maxLength,
              textCapitalization: TextCapitalization.words,
              onChanged: widget.onChanged,
              decoration: InputDecoration(labelText: widget.label)),
          optionsViewBuilder: (_, onSelected, options) => Align(
              alignment: Alignment.topLeft,
              child: Material(
                  color: NoxPalette.raised,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                      width: box.maxWidth,
                      child: ListView(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          children: [
                            for (final name in options)
                              ListTile(
                                  title: Text(name),
                                  onTap: () => onSelected(name))
                          ]))))));
}
