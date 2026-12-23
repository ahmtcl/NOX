import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../../profile/presentation/personal_profile_page.dart';
import 'legal_texts.dart';

class LegalPage extends StatelessWidget {
  const LegalPage({super.key, required this.isPrivacy});
  final bool isPrivacy;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sections = isPrivacy
        ? (l10n.isTurkish ? privacyTr : privacyEn)
        : (l10n.isTurkish ? termsTr : termsEn);
    return PersonalProfileFrame(
      title: isPrivacy ? l10n.privacyPolicyTitle : l10n.termsOfServiceTitle,
      children: [
        for (final section in sections)
          ProfileInfoCard(title: section.title, value: section.body),
      ],
    );
  }
}
