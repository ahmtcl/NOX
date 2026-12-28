import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/nox_theme.dart';

/// Type for the answers to a question: short words are loud, long ones stay
/// easy to read. Chat messages keep one calm size instead.
TextStyle noxVoice(String text, Color color) {
  final length = text.characters.length;
  if (length <= 16) {
    return NoxType.style(900, width: 80, size: 38, height: 1, color: color);
  }
  if (length <= 36) {
    return NoxType.style(800, width: 95, size: 25, height: 1.12, color: color);
  }
  return NoxType.style(500, size: 17, height: 1.32, color: color);
}

/// One message as a slab growing out of its sender's edge of the screen.
class NoxMessage extends StatelessWidget {
  const NoxMessage(
      {super.key,
      this.text = '',
      this.content,
      required this.own,
      required this.tone,
      this.time});
  final String text;

  /// Stands in for the text and takes its colour, as a recording does.
  final Widget? content;
  final bool own;

  /// The other person's tone.
  final NoxTone tone;
  final DateTime? time;

  @override
  Widget build(BuildContext context) {
    final color = own ? tone.mine : tone;
    final style = NoxType.style(500, size: 16, height: 1.35, color: color.ink);
    const round = Radius.circular(22);
    return Align(
        alignment: own ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .8),
                child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
                    decoration: BoxDecoration(
                        color: color.slab,
                        borderRadius: own
                            ? const BorderRadius.horizontal(left: round)
                            : const BorderRadius.horizontal(right: round)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          content == null
                              ? Text(text, style: style)
                              : DefaultTextStyle(style: style, child: content!),
                          if (time != null) ...[
                            const SizedBox(height: 3),
                            Text(
                                TimeOfDay.fromDateTime(time!.toLocal())
                                    .format(context),
                                style: NoxType.style(600,
                                    size: 11, height: 1.2, color: color.ink)),
                          ],
                        ])))));
  }
}

class NoxComposer extends StatelessWidget {
  const NoxComposer(
      {super.key,
      required this.controller,
      required this.hint,
      required this.sending,
      required this.enabled,
      required this.onSend,
      this.onChanged,
      this.maxLength,
      this.sendKey,
      this.field,
      this.action});

  /// Stand in for the text field and for the send button.
  final Widget? field, action;
  final TextEditingController controller;
  final String hint;
  final bool sending, enabled;
  final VoidCallback? onSend;
  final ValueChanged<String>? onChanged;
  final int? maxLength;
  final Key? sendKey;

  @override
  Widget build(BuildContext context) {
    const border = OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(32)),
        borderSide: BorderSide.none);
    return DecoratedBox(
        decoration: const BoxDecoration(
            color: NoxPalette.raised,
            borderRadius: BorderRadius.all(Radius.circular(32))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
              child: field ??
                  TextField(
                      controller: controller,
                      enabled: enabled && !sending,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: maxLength,
                      maxLengthEnforcement: MaxLengthEnforcement.none,
                      textCapitalization: TextCapitalization.sentences,
                      style: NoxType.style(600,
                          size: 16, height: 1.3, color: NoxPalette.text),
                      // The limit only matters near the end.
                      buildCounter: (_,
                              {required currentLength,
                              required isFocused,
                              maxLength}) =>
                          maxLength == null || currentLength < maxLength - 100
                              ? null
                              : Text('$currentLength/$maxLength'),
                      onChanged: onChanged,
                      decoration: InputDecoration(
                          hintText: hint,
                          filled: false,
                          contentPadding:
                              const EdgeInsets.fromLTRB(20, 15, 8, 15),
                          border: border,
                          enabledBorder: border,
                          disabledBorder: border,
                          focusedBorder: border))),
          Padding(
              padding: const EdgeInsets.all(4),
              child: action ??
                  IconButton.filled(
                      key: sendKey,
                      tooltip: 'Gönder',
                      style: IconButton.styleFrom(
                          fixedSize: const Size(48, 48),
                          backgroundColor: NoxPalette.lilac,
                          foregroundColor: NoxPalette.ground,
                          disabledBackgroundColor: NoxPalette.line,
                          disabledForegroundColor: NoxPalette.muted),
                      onPressed: enabled && !sending ? onSend : null,
                      icon: sending
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  semanticsLabel: 'Gönderiliyor…'))
                          : const Icon(Icons.arrow_forward_rounded, size: 26))),
        ]));
  }
}
