import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../../discovery/application/discovery_controller.dart';
import '../../discovery/application/discovery_room_controller.dart';
import '../../match/application/match_controller.dart';
import '../../profile/application/personal_profile_provider.dart';
import '../application/safety_controller.dart';
import '../domain/safety_models.dart';

/// Block, report and unmatch. Every screen that shows another member has it.
class MemberSafetyActions extends ConsumerStatefulWidget {
  const MemberSafetyActions(
      {super.key,
      required this.otherUid,
      this.canEndMatch = false,
      this.closesPage = true,
      this.label});
  final String otherUid;
  final bool canEndMatch;

  /// Leaves the current page once the other member is gone.
  final bool closesPage;

  /// Words instead of the three dots.
  final String? label;
  @override
  ConsumerState<MemberSafetyActions> createState() => _MemberSafetyState();
}

class _MemberSafetyState extends ConsumerState<MemberSafetyActions> {
  String get otherUid => widget.otherUid;
  @override
  Widget build(BuildContext context) => widget.label != null
      ? TextButton(
          style: TextButton.styleFrom(
              padding: EdgeInsets.zero, minimumSize: const Size(48, 48)),
          onPressed: _options,
          child: Text(widget.label!))
      : IconButton(
          tooltip: AppLocalizations.of(context).safetyOptions,
          onPressed: _options,
          icon: const Icon(Icons.more_horiz));
  void _options() {
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null || uid == otherUid) return;
    final l = AppLocalizations.of(context);
    showModalBottomSheet(
        context: context,
        builder: (_) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                  child: Text(l.safetyOptions,
                      style: Theme.of(context).textTheme.titleLarge)),
              if (widget.canEndMatch)
                ListTile(
                    leading: const Icon(Icons.heart_broken_outlined),
                    title: Text(l.matchEnd),
                    onTap: () {
                      Navigator.pop(context);
                      _endMatch();
                    }),
              ListTile(
                  leading: const Icon(Icons.block_outlined),
                  title: Text(l.discoveryBlock),
                  onTap: () {
                    Navigator.pop(context);
                    _block();
                  }),
              ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: Text(l.discoveryReport),
                  onTap: () {
                    Navigator.pop(context);
                    _report();
                  }),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(l.safetyCancel)),
              const SizedBox(height: 8),
            ])));
  }

  Future<void> _block() async {
    // The card can be reused for someone else while the dialog is open.
    final target = otherUid;
    final l = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: Text(l.safetyBlockTitle),
                content: Text(l.safetyBlockBody),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: Text(l.safetyCancel)),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: Text(l.discoveryBlock))
                ]));
    if (yes != true || !mounted) return;
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final ok = await ref
        .read(safetyControllerProvider.notifier)
        .block(BlockedUser(blockerUid: uid, blockedUid: target));
    messenger.showSnackBar(
        SnackBar(content: Text(ok ? l.safetyBlocked : l.safetyFailed)));
    if (ok) _memberGone(container, navigator, target);
  }

  Future<void> _endMatch() async {
    // The card can be reused for someone else while the dialog is open.
    final target = otherUid;
    final l = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: Text(l.matchEndTitle),
                content: Text(l.matchEndBody),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: Text(l.safetyCancel)),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: Text(l.matchEnd))
                ]));
    if (yes != true || !mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await ref.read(endMatchProvider)(target);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.safetyFailed)));
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text(l.matchEnded)));
    _memberGone(container, navigator, target);
  }

  // Live lists can drop this member, and this button with them, before the
  // server call returns, so cleanup must not depend on the widget being mounted.
  void _memberGone(
      ProviderContainer container, NavigatorState navigator, String target) {
    final uid = container.read(authControllerProvider).user?.id;
    container.read(discoveryControllerProvider.notifier).removeProfile(target);
    container.invalidate(matchControllerProvider);
    container.invalidate(personalBlocksProvider);
    if (uid != null) container.invalidate(discoveryRoomProvider(uid));
    if (mounted && widget.closesPage && navigator.canPop()) navigator.pop();
  }

  void _report() {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => _ReportForm(otherUid: otherUid));
  }
}

class _ReportForm extends ConsumerStatefulWidget {
  const _ReportForm({required this.otherUid});
  final String otherUid;
  @override
  ConsumerState<_ReportForm> createState() => _ReportState();
}

class _ReportState extends ConsumerState<_ReportForm> {
  ReportReason? reason;
  var also = false;
  final details = TextEditingController();
  var sending = false;
  @override
  void dispose() {
    details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    return SafeArea(
        child: Padding(
            padding: EdgeInsets.fromLTRB(
                20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(l.safetyReportTitle,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(l.safetyConfidential,
                      style: const TextStyle(color: NoxPalette.muted)),
                  const SizedBox(height: 12),
                  RadioGroup<ReportReason>(
                    groupValue: reason,
                    onChanged: (value) => setState(() => reason = value),
                    child: Column(children: [
                      for (final r in ReportReason.values)
                        RadioListTile<ReportReason>(
                            value: r, title: Text(l.reportReason(r))),
                    ]),
                  ),
                  if (reason != null) ...[
                    Text(l.safetyDetails),
                    TextField(
                        controller: details,
                        maxLength: 500,
                        maxLines: 4,
                        decoration:
                            InputDecoration(hintText: l.safetyDetailsHint))
                  ],
                  SwitchListTile(
                      value: also,
                      onChanged: (v) => setState(() => also = v),
                      title: Text(l.safetyAlsoBlock)),
                  FilledButton(
                      onPressed: reason == null || sending
                          ? null
                          : () async {
                              setState(() => sending = true);
                              final uid =
                                  ref.read(authControllerProvider).user?.id;
                              final ok = uid != null &&
                                  await ref
                                      .read(safetyControllerProvider.notifier)
                                      .report(
                                          UserReport(
                                              reporterUid: uid,
                                              reportedUid: widget.otherUid,
                                              reason: reason!,
                                              details: details.text),
                                          alsoBlock: also);
                              if (!mounted) return;
                              setState(() => sending = false);
                              if (ok) {
                                navigator.pop();
                                messenger.showSnackBar(
                                    SnackBar(content: Text(l.safetyReceived)));
                              } else {
                                messenger.showSnackBar(
                                    SnackBar(content: Text(l.safetyFailed)));
                              }
                            },
                      child: Text(l.safetySubmit))
                ]))));
  }
}
