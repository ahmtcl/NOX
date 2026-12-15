import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_localizations.dart';
import '../../auth/application/auth_controller.dart';
import '../../safety/application/safety_controller.dart';
import '../../safety/domain/safety_models.dart';
import '../application/chat_controller.dart';

class ChatSafetyActions extends ConsumerStatefulWidget {
  const ChatSafetyActions({super.key, required this.session});
  final ChatSession session;
  @override
  ConsumerState<ChatSafetyActions> createState() => _ChatSafetyState();
}

class _ChatSafetyState extends ConsumerState<ChatSafetyActions> {
  String get otherUid =>
      widget.session.currentUserUid == widget.session.userAUid
          ? widget.session.userBUid
          : widget.session.userAUid;
  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: AppLocalizations.of(context).safetyOptions,
      onPressed: _options,
      icon: const Icon(Icons.more_horiz));
  void _options() {
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid != widget.session.currentUserUid ||
        ![widget.session.userAUid, widget.session.userBUid].contains(uid) ||
        uid == otherUid) return;
    final l = AppLocalizations.of(context);
    showModalBottomSheet(
        context: context,
        builder: (_) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(l.safetyOptions),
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
                  child: Text(l.safetyCancel))
            ])));
  }

  Future<void> _block() async {
    final l = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
                title: Text(l.safetyBlockTitle),
                content: Text(l.safetyBlockBody),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(l.safetyCancel)),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(l.discoveryBlock))
                ]));
    if (yes != true) return;
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null) return;
    final ok = await ref
        .read(safetyControllerProvider.notifier)
        .block(BlockedUser(blockerUid: uid, blockedUid: otherUid));
    if (!mounted) return;
    messenger.showSnackBar(
        SnackBar(content: Text(ok ? l.safetyBlocked : l.safetyFailed)));
    if (ok) navigator.pop();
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
                  Text(l.safetyConfidential),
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
