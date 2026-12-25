import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../safety/domain/safety_models.dart';
import '../application/report_controller.dart';
import '../data/report_api.dart';
import 'review_widgets.dart';

/// Everything that is known about one reported member, and the decision.
class ReportCasePage extends ConsumerStatefulWidget {
  const ReportCasePage({super.key, required this.uid});
  final String uid;

  @override
  ConsumerState<ReportCasePage> createState() => _ReportCasePageState();
}

class _ReportCasePageState extends ConsumerState<ReportCasePage> {
  bool _busy = false;

  Future<void> _decide(ReportCase shown, ReportAction action,
      {ReportReason? reason, int? days}) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    messenger.hideCurrentSnackBar();
    try {
      await ref
          .read(reportApiProvider)
          .decide(shown, action, reason: reason, days: days);
      messenger.showSnackBar(SnackBar(content: Text(l.reportDone(action))));
      if (!mounted) return;
      ref.invalidate(reportQueueProvider);
      ref.invalidate(restrictedMembersProvider);
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/settings/reports');
      }
    } on Object catch (error) {
      final code = error is ReportFailure ? error.code : 'unavailable';
      messenger.showSnackBar(SnackBar(content: Text(l.reportError(code))));
      if (mounted && code != 'unavailable') {
        ref.invalidate(reportCaseProvider(widget.uid));
        ref.invalidate(reportQueueProvider);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _act(ReportCase shown) async {
    final choice = await showModalBottomSheet<_Choice>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _ActionSheet(shown: shown));
    if (choice == null || !mounted) return;
    await _decide(shown, choice.action,
        reason: choice.reason, days: choice.days);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final value = ref.watch(reportCaseProvider(widget.uid));
    final shown = value.isLoading ? null : value.valueOrNull;
    final open = shown != null && shown.reports.isNotEmpty;
    return Scaffold(
        appBar: AppBar(title: Text(l.reportCaseTitle)),
        bottomNavigationBar: open
            ? _Bar(
                onDismiss:
                    _busy ? null : () => _decide(shown, ReportAction.dismiss),
                onAct: _busy || !shown.exists ? null : () => _act(shown))
            : null,
        body: NoxBackdrop(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: value.when(
                        skipLoadingOnRefresh: false,
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, _) => ReviewStatus.failed(
                            denied: error is ReportFailure &&
                                error.code == 'accessDenied',
                            title: l.reportLoadFailed,
                            deniedBody: l.reportDenied,
                            onRetry: () =>
                                ref.invalidate(reportCaseProvider(widget.uid))),
                        data: (shown) => shown.reports.isEmpty
                            ? ReviewStatus(NoxStatus(
                                icon: Icons.check_rounded,
                                title: l.reportCaseDone))
                            : _Case(shown))))));
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.onDismiss, required this.onAct});
  final VoidCallback? onDismiss, onAct;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Widget label(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
    return ColoredBox(
        color: NoxPalette.ground,
        child: SafeArea(
            top: false,
            child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                        child: Row(spacing: 10, children: [
                          Expanded(
                              child: OutlinedButton(
                                  onPressed: onDismiss,
                                  child: label(l.reportDismiss))),
                          Expanded(
                              child: FilledButton(
                                  onPressed: onAct, child: label(l.reportAct))),
                        ]))))));
  }
}

class _Case extends StatelessWidget {
  const _Case(this.shown);
  final ReportCase shown;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context).textTheme;
    const muted = TextStyle(color: NoxPalette.muted, height: 1.4);
    final member = l.memberTitle(shown.name, shown.age);
    String reporterName(int i) =>
        shown.reporters.elementAtOrNull(i)?.name ?? l.reviewNoName;
    Widget heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(text, style: theme.titleMedium));
    return ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          NoxTitle(member),
          if (!shown.exists) ...[
            const SizedBox(height: 8),
            Text(l.reportGone, style: muted),
          ],
          if (shown.restriction case final standing?) ...[
            const SizedBox(height: 8),
            Text(l.standingShort(standing),
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          for (final text in shown.texts) ...[
            const SizedBox(height: 8),
            Text(text, style: muted),
          ],
          if (shown.photos.isNotEmpty) ...[
            const SizedBox(height: 14),
            SizedBox(
                height: 140,
                child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: shown.photos.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, i) => Material(
                        color: NoxPalette.card,
                        borderRadius: BorderRadius.circular(18),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                            onTap: () => PhotoZoom.open(context,
                                shown.photos[i], l.reviewPhotoOf(member)),
                            child: Image.memory(shown.photos[i],
                                width: 105,
                                fit: BoxFit.cover,
                                semanticLabel: l.reviewPhotoOf(member)))))),
          ],
          heading(l.reportCount(shown.reports.length, shown.waiting)),
          for (final report in shown.reports)
            NoxCard(
                margin: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                    width: double.infinity,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.reportReason(report.reason),
                              style: theme.titleMedium),
                          if (report.details != null) ...[
                            const SizedBox(height: 6),
                            Text(report.details!,
                                style: const TextStyle(height: 1.4)),
                          ],
                          const SizedBox(height: 6),
                          Text(
                              '${reporterName(report.by)} · ${l.dateTime(report.at)}',
                              style: muted),
                        ]))),
          for (final (i, reporter) in shown.reporters.indexed) ...[
            heading(l.reportTalk(reporterName(i))),
            if (reporter.messages.isEmpty)
              Text(l.reportNoTalk, style: muted)
            else
              for (final message in reporter.messages)
                Align(
                    alignment: message.byReported
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    child: Container(
                        margin: EdgeInsets.fromLTRB(message.byReported ? 0 : 36,
                            0, message.byReported ? 36 : 0, 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                            color: message.byReported
                                ? NoxPalette.raised
                                : NoxPalette.card,
                            borderRadius: BorderRadius.circular(18)),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  message.byReported
                                      ? shown.name ?? l.reviewNoName
                                      : reporterName(i),
                                  style: theme.bodySmall),
                              const SizedBox(height: 2),
                              Text(message.text),
                            ]))),
          ],
          if (shown.history.isNotEmpty) ...[
            heading(l.reportHistory),
            for (final past in shown.history)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                      [
                        l.reportPast(past.action, past.days),
                        if (past.reason != null) l.reportReason(past.reason!),
                        l.dateTime(past.at)
                      ].join(' · '),
                      style: muted)),
          ],
        ]);
  }
}

typedef _Choice = ({ReportAction action, int? days, ReportReason reason});

class _ActionSheet extends StatefulWidget {
  const _ActionSheet({required this.shown});
  final ReportCase shown;

  @override
  State<_ActionSheet> createState() => _ActionSheetState();
}

class _ActionSheetState extends State<_ActionSheet> {
  (ReportAction, int?)? _action;
  late ReportReason _reason = widget.shown.reports.first.reason;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context).textTheme;
    final action = _action;
    return SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l.reportAct, style: theme.titleLarge),
                  const SizedBox(height: 8),
                  RadioGroup<(ReportAction, int?)>(
                      groupValue: action,
                      onChanged: (value) => setState(() => _action = value),
                      child: Column(children: [
                        for (final option in [
                          // A closed account cannot read a warning.
                          if (widget.shown.restriction == null)
                            (ReportAction.warn, null),
                          (ReportAction.suspend, 1),
                          (ReportAction.suspend, 7),
                          (ReportAction.suspend, 30),
                          (ReportAction.close, null),
                        ])
                          RadioListTile<(ReportAction, int?)>(
                              contentPadding: EdgeInsets.zero,
                              value: option,
                              title: Text(l.reportOption(option.$1, option.$2)),
                              subtitle: Text(l.reportOptionBody(option.$1))),
                      ])),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ReportReason>(
                      initialValue: _reason,
                      isExpanded: true,
                      decoration:
                          InputDecoration(labelText: l.reportTellReason),
                      items: [
                        for (final reason in ReportReason.values)
                          DropdownMenuItem(
                              value: reason,
                              child: Text(l.reportReason(reason),
                                  overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (value) =>
                          setState(() => _reason = value ?? _reason)),
                  const SizedBox(height: 20),
                  FilledButton(
                      onPressed: action == null
                          ? null
                          : () => Navigator.pop<_Choice>(context, (
                                action: action.$1,
                                days: action.$2,
                                reason: _reason
                              )),
                      child: Text(l.reportApply)),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(l.safetyCancel)),
                ])));
  }
}
