import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../../profile/presentation/account_settings_page.dart';
import '../application/standing_controller.dart';
import '../data/standing_repository.dart';

/// A warning to read, or why and until when the account is closed. The router
/// brings the member here and lets them go once it is over.
class StandingPage extends ConsumerStatefulWidget {
  const StandingPage({super.key});

  @override
  ConsumerState<StandingPage> createState() => _StandingPageState();
}

class _StandingPageState extends ConsumerState<StandingPage> {
  bool _busy = false;

  Future<void> _acknowledge() async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).safetyFailed;
    setState(() => _busy = true);
    try {
      await ref.read(standingRepositoryProvider).acknowledge();
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final standing = ref.watch(standingNoticeProvider);
    // For the moment between the end of a restriction and the next page.
    if (standing == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final warned = standing.status == StandingStatus.warned;
    final young = standing.declared;
    return AuthScaffold(
        title:
            young ? l.standingUnderageTitle : l.standingTitle(standing.status),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          NoxCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(l.standingReason,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                Text(l.reportReason(standing.reason),
                    style: Theme.of(context).textTheme.titleMedium),
                if (standing.until case final until?) ...[
                  const SizedBox(height: 14),
                  Text(l.standingUntil,
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text(l.dateTime(until),
                      style: Theme.of(context).textTheme.titleMedium),
                ],
              ])),
          const SizedBox(height: 16),
          Text(young ? l.standingUnderageBody : l.standingBody(standing.status),
              style: const TextStyle(height: 1.45)),
          const SizedBox(height: 20),
          if (warned)
            FilledButton(
                onPressed: _busy ? null : _acknowledge,
                child: Text(l.standingUnderstood)),
          TextButton(
              onPressed: () => context.push('/legal/terms'),
              child: Text(l.termsOfServiceTitle)),
          if (!warned) ...[
            TextButton(
                onPressed: () =>
                    ref.read(authControllerProvider.notifier).signOut(),
                child: Text(l.logout)),
            TextButton(
                onPressed: () => showDeleteAccount(context),
                child: Text(l.standingDelete,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error))),
          ],
        ]));
  }
}
