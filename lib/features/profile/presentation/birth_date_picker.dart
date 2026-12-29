import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../data/birth_date_api.dart';

/// Asks for a birth date without hinting at the answer NOX needs: every date
/// can be chosen and nothing is chosen beforehand. Returns only an adult's
/// date that the member confirmed.
Future<DateTime?> askBirthDate(
    BuildContext context, WidgetRef ref, DateTime? current) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final api = ref.read(birthDateApiProvider);
  // The UTC date, because the server and the Firestore rules compare in UTC.
  final now = DateTime.now().toUtc();
  final picked = await showDatePicker(
    context: context,
    initialDate: current == null
        ? null
        : DateTime(current.year, current.month, current.day),
    firstDate: DateTime(now.year - 100),
    lastDate: DateTime(now.year, now.month, now.day),
    initialDatePickerMode: DatePickerMode.year,
    helpText: l.profileBirthDatePick,
  );
  if (picked == null || !context.mounted) return null;
  final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
              title: Text(l.birthDateConfirmTitle(
                  MaterialLocalizations.of(context).formatCompactDate(picked))),
              content: Text(l.birthDateConfirmBody),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(l.birthDateCorrect)),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(l.birthDateConfirm)),
              ]));
  if (sure != true) return null;
  final birthDate = DateTime.utc(picked.year, picked.month, picked.day);
  try {
    return await api.declareAdult(birthDate) ? birthDate : null;
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l.birthDateFailed)));
    return null;
  }
}
