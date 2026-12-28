import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../application/push_controller.dart';

/// Asks once, where there is already someone to hear from.
class NotifyCard extends ConsumerWidget {
  const NotifyCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(pushAccessProvider).valueOrNull != PushAccess.ask) {
      return const SizedBox();
    }
    final l = AppLocalizations.of(context);
    final access = ref.read(pushAccessProvider.notifier);
    return NoxCard(
        margin: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l.pushAskTitle, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(l.pushAskBody,
              style: const TextStyle(color: NoxPalette.muted, height: 1.4)),
          const SizedBox(height: 14),
          FilledButton(
              onPressed: () => access.request(), child: Text(l.pushAskYes)),
          TextButton(onPressed: access.notNow, child: Text(l.pushAskNo)),
        ]));
  }
}
