import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../premium/application/membership_controller.dart';
import '../../profile/presentation/personal_profile_page.dart';
import '../application/presence_controller.dart';
import '../data/presence_repository.dart';
import 'deck_closed_view.dart';

/// One choice instead of three switches that look alike.
class VisibilityPage extends ConsumerStatefulWidget {
  const VisibilityPage({super.key});

  @override
  ConsumerState<VisibilityPage> createState() => _VisibilityPageState();
}

class _VisibilityPageState extends ConsumerState<VisibilityPage> {
  PresenceMode? _chosen;
  int? _days = 7;
  var _saving = false;

  Future<void> _save(PresenceMode mode) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(presenceRepositoryProvider)
          .set(mode, days: mode == PresenceMode.away ? _days : null);
      messenger.showSnackBar(SnackBar(content: Text(l.presenceSaved)));
      _chosen = null;
    } on PresenceFailure catch (failure) {
      messenger
          .showSnackBar(SnackBar(content: Text(l.presenceError(failure.code))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.presenceError(''))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final presence = ref.watch(presenceProvider);
    const muted = TextStyle(color: NoxPalette.muted, height: 1.4);
    return PersonalProfileFrame(
        title: l.presenceTitle,
        children: presence.when(
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (_, __) => [
                  Text(l.pushLoadFailed),
                  TextButton(
                      onPressed: () => ref.invalidate(presenceProvider),
                      child: Text(l.matchesRetry)),
                ],
            data: (presence) {
              final now = presence.modeAt(DateTime.now());
              final mode = _chosen ?? now;
              final locked = mode == PresenceMode.incognito &&
                  !ref.watch(incomingAccessProvider);
              return [
                NoxCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: RadioGroup<PresenceMode>(
                        groupValue: mode,
                        onChanged: (value) {
                          if (!_saving) setState(() => _chosen = value);
                        },
                        child: Column(children: [
                          for (final option in PresenceMode.values)
                            RadioListTile<PresenceMode>(
                                value: option,
                                title: Text(l.presenceName(option)),
                                subtitle: Text(l.presenceBody(option))),
                        ]))),
                if (mode == PresenceMode.away) ...[
                  const SizedBox(height: 16),
                  Text(l.awayHowLong,
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final days in const [1, 7, null])
                      ChoiceChip(
                          label: Text(l.awayDays(days)),
                          selected: _days == days,
                          onSelected: _saving
                              ? null
                              : (_) => setState(() => _days = days)),
                  ]),
                  if (now == PresenceMode.away) ...[
                    const SizedBox(height: 12),
                    Text(
                        presence.until == null
                            ? l.awayOpenEnd
                            : l.awayUntil(dayAndTime(context, presence.until!)),
                        style: muted),
                  ],
                ],
                if (locked) ...[
                  const SizedBox(height: 16),
                  Text(l.incognitoLocked, style: muted),
                ],
                const SizedBox(height: 24),
                locked
                    ? FilledButton(
                        onPressed: () => context.go('/premium'),
                        child: Text(l.incognitoPlan))
                    : FilledButton(
                        onPressed: _saving ? null : () => _save(mode),
                        child: Text(l.presenceSave)),
              ];
            }));
  }
}
