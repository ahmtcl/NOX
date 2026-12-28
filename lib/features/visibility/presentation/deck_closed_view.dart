import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/nox_ui.dart';
import '../application/presence_controller.dart';
import '../data/presence_repository.dart';

/// "4 Oca 14:30", in the way of the phone.
String dayAndTime(BuildContext context, DateTime time) {
  final day = MaterialLocalizations.of(context).formatShortMonthDay(time);
  return '$day ${TimeOfDay.fromDateTime(time).format(context)}';
}

/// Stands in for the people while the member cannot be found either.
class DeckClosedView extends ConsumerStatefulWidget {
  const DeckClosedView(this.reason, {super.key});
  final DeckClosed reason;

  @override
  ConsumerState<DeckClosedView> createState() => _DeckClosedViewState();
}

class _DeckClosedViewState extends ConsumerState<DeckClosedView> {
  var _busy = false;

  Future<void> _open() async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final repository = ref.read(presenceRepositoryProvider);
      await (widget.reason == DeckClosed.away
          ? repository.comeBack()
          : repository.set(PresenceMode.open));
    } on PresenceFailure catch (failure) {
      messenger
          .showSnackBar(SnackBar(content: Text(l.presenceError(failure.code))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.presenceError(''))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final away = widget.reason == DeckClosed.away;
    final until = ref.watch(presenceProvider).valueOrNull?.until;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      NoxStatus(
          icon: away ? Icons.pause_rounded : Icons.visibility_off_outlined,
          title: away ? l.awayTitle : l.incognitoOverTitle,
          body: away
              ? '${l.awayBody}${until == null ? '' : ' ${l.awayUntil(dayAndTime(context, until))}'}'
              : l.incognitoOverBody,
          actionLabel: away ? l.awayBack : l.presenceOpen,
          onAction: _open,
          primary: true),
      if (!away) ...[
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(children: [
              TextButton(
                  onPressed: () => context.go('/premium'),
                  child: Text(l.incognitoPlan)),
              TextButton(
                  onPressed: () => context.push('/settings/visibility'),
                  child: Text(l.presenceAway)),
            ])),
      ],
      const SizedBox(height: 16),
    ]);
  }
}
