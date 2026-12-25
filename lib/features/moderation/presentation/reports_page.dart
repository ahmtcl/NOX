import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../application/report_controller.dart';
import '../data/report_api.dart';
import 'review_widgets.dart';

/// Reported members, and those an administrator has closed out.
class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  bool _restricted = false, _busy = false;

  Future<void> _lift(RestrictedMember member) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(l.reportLiftTitle),
                content: Text(l.reportLiftBody),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(l.safetyCancel)),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(l.reportLift)),
                ]));
    if (yes != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(reportApiProvider).lift(member.uid);
      messenger.showSnackBar(SnackBar(content: Text(l.reportLifted)));
    } on Object catch (error) {
      messenger.showSnackBar(SnackBar(
          content: Text(l.reportError(
              error is ReportFailure ? error.code : 'unavailable'))));
    } finally {
      if (mounted) {
        ref.invalidate(restrictedMembersProvider);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    void reload() => ref.invalidate(
        _restricted ? restrictedMembersProvider : reportQueueProvider);
    Widget show<T>(AsyncValue<T> value, Widget Function(T) data) => value.when(
        skipLoadingOnRefresh: false,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ReviewStatus.failed(
            denied: error is ReportFailure && error.code == 'accessDenied',
            title: l.reportLoadFailed,
            deniedBody: l.reportDenied,
            onRetry: reload),
        data: data);
    Widget list(List<Widget> children) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: children);

    return Scaffold(
        appBar: AppBar(title: Text(l.reportsTitle)),
        body: NoxBackdrop(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                              child: Wrap(spacing: 8, runSpacing: 8, children: [
                                for (final closed in const [false, true])
                                  ChoiceChip(
                                      label: Text(closed
                                          ? l.reportsRestricted
                                          : l.reportsWaiting),
                                      selected: _restricted == closed,
                                      onSelected: (_) =>
                                          setState(() => _restricted = closed)),
                              ])),
                          Expanded(
                              child: _restricted
                                  ? show(
                                      ref.watch(restrictedMembersProvider),
                                      (members) => members.isEmpty
                                          ? ReviewStatus(NoxStatus(
                                              icon: Icons.check_rounded,
                                              title: l.restrictedEmpty))
                                          : list([
                                              for (final m in members)
                                                MemberTile(
                                                    name: l.memberTitle(
                                                        m.name, m.age),
                                                    lines: [
                                                      l.standingShort(
                                                          m.standing),
                                                      l.reportReason(
                                                          m.standing.reason)
                                                    ],
                                                    action: TextButton(
                                                        onPressed: _busy
                                                            ? null
                                                            : () => _lift(m),
                                                        child:
                                                            Text(l.reportLift)))
                                            ]))
                                  : show(
                                      ref.watch(reportQueueProvider),
                                      (queue) => queue.items.isEmpty
                                          ? ReviewStatus(NoxStatus(
                                              icon: Icons.check_rounded,
                                              title: l.reportsEmptyTitle,
                                              body: l.reportsEmptyBody,
                                              actionLabel: l.reviewRefresh,
                                              onAction: reload))
                                          : list([
                                              Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          bottom: 12),
                                                  child: Text(
                                                      l.reportsCount(
                                                          queue.total),
                                                      style: const TextStyle(
                                                          color: NoxPalette
                                                              .muted))),
                                              for (final m in queue.items)
                                                MemberTile(
                                                    name: l.memberTitle(
                                                        m.name, m.age),
                                                    urgent: m.urgent,
                                                    lines: [
                                                      l.reportPeople(m.people),
                                                      m.reasons
                                                          .map(l.reportReason)
                                                          .join(' · ')
                                                    ],
                                                    onTap: () => context.push(
                                                        '/settings/reports/${Uri.encodeComponent(m.uid)}')),
                                            ]))),
                        ])))));
  }
}

class MemberTile extends StatelessWidget {
  const MemberTile(
      {super.key,
      required this.name,
      required this.lines,
      this.urgent = false,
      this.onTap,
      this.action});
  final String name;
  final List<String> lines;
  final bool urgent;
  final VoidCallback? onTap;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
          color: NoxPalette.card,
          borderRadius: BorderRadius.circular(NoxRadius.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: onTap,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                  child: Row(children: [
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          if (urgent) ...[
                            Text(AppLocalizations.of(context).reportUrgent,
                                style: NoxType.style(800,
                                    size: 13,
                                    color:
                                        Theme.of(context).colorScheme.error)),
                            const SizedBox(height: 4),
                          ],
                          Text(name,
                              style: Theme.of(context).textTheme.titleMedium),
                          for (final line in lines) ...[
                            const SizedBox(height: 4),
                            Text(line,
                                style: const TextStyle(
                                    color: NoxPalette.muted, height: 1.35)),
                          ],
                          if (action != null) ...[
                            const SizedBox(height: 4),
                            action!
                          ],
                        ])),
                    if (onTap != null)
                      const Icon(Icons.arrow_forward_rounded,
                          size: 20, color: NoxPalette.muted),
                  ])))));
}
