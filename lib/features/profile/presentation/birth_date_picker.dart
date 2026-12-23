import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../domain/profile_setup_draft.dart';

/// Offers only dates that make the member at least [minimumUserAge] today.
/// "Today" is the UTC date because the Firestore rules compare in UTC.
Future<DateTime?> pickAdultBirthDate(
    BuildContext context, DateTime? current) async {
  final now = DateTime.now().toUtc();
  final latest = DateTime(now.year - minimumUserAge, now.month, now.day);
  final picked = await showDatePicker(
    context: context,
    initialDate: current == null
        ? latest
        : DateTime(current.year, current.month, current.day),
    firstDate: DateTime(now.year - 100),
    lastDate: latest,
    initialDatePickerMode: DatePickerMode.year,
    helpText: AppLocalizations.of(context).profileBirthDatePick,
  );
  return picked == null
      ? null
      : DateTime.utc(picked.year, picked.month, picked.day);
}
