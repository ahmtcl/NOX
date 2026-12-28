import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../domain/message_signs.dart';
import 'member_safety_actions.dart';

/// Asks once more before hurtful words leave; the member decides.
Future<bool> confirmMessage(BuildContext context, String text) async {
  if (!messageSigns(text).contains(MessageSign.rude)) return true;
  final l = AppLocalizations.of(context);
  return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                  title: Text(l.careTitle),
                  content: Text(l.careBody),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: Text(l.careSend)),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: Text(l.careEdit)),
                  ])) ??
      false;
}

/// A quiet line under a received message; its sender never learns of it.
class MessageCare extends StatefulWidget {
  const MessageCare({super.key, required this.text, required this.otherUid});
  final String text, otherUid;

  @override
  State<MessageCare> createState() => _MessageCareState();
}

class _MessageCareState extends State<MessageCare> {
  late var _signs = messageSigns(widget.text);

  @override
  void didUpdateWidget(MessageCare old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _signs = messageSigns(widget.text);
  }

  @override
  Widget build(BuildContext context) {
    if (_signs.isEmpty) return const SizedBox();
    final l = AppLocalizations.of(context);
    final note = _signs.contains(MessageSign.money)
        ? l.careMoney
        : _signs.contains(MessageSign.link)
            ? l.careLink
            : null;
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 48, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (note != null)
            Text(note,
                style: const TextStyle(
                    fontSize: 13, height: 1.35, color: NoxPalette.muted)),
          MemberSafetyActions(
              otherUid: widget.otherUid,
              canEndMatch: true,
              label: _signs.contains(MessageSign.rude)
                  ? l.careBothered
                  : l.careReport),
        ]));
  }
}
