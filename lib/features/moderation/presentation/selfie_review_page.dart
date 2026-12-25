import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../verification/application/verification_controller.dart';
import '../../verification/data/verification_api.dart';
import 'review_widgets.dart';

/// Selfies next to the profile photos they should match, for administrators.
class SelfieReviewPage extends ConsumerStatefulWidget {
  const SelfieReviewPage({super.key});

  @override
  ConsumerState<SelfieReviewPage> createState() => _SelfieReviewPageState();
}

class _SelfieReviewPageState extends ConsumerState<SelfieReviewPage> {
  bool _busy = false;

  // The selfie is deleted with the decision, so there is no way back: both
  // answers ask once more.
  Future<void> _decide(
      WaitingSelfie item, SelfieComparison shown, bool approve) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final answer = await showDialog<String>(
        context: context,
        builder: (context) => approve
            ? AlertDialog(
                title: Text(l.selfieApproveTitle),
                content: Text(l.selfieApproveBody),
                actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(l.safetyCancel)),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, ''),
                        child: Text(l.selfieGive)),
                  ])
            : SimpleDialog(title: Text(l.selfieRejectTitle), children: [
                for (final reason in const ['different', 'pose', 'unclear'])
                  SimpleDialogOption(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 14),
                      onPressed: () => Navigator.pop(context, reason),
                      child: Text(l.selfieReason(reason))),
              ]));
    if (answer == null || !mounted || _busy) return;
    setState(() => _busy = true);
    messenger.hideCurrentSnackBar();
    try {
      await ref
          .read(selfieQueueProvider.notifier)
          .decide(item.uid, shown, reason: approve ? null : answer);
      messenger.showSnackBar(SnackBar(
          content: Text(approve ? l.selfieApproved : l.selfieRejected)));
    } on Object catch (error) {
      if (!mounted) return;
      final code = error is VerificationFailure ? error.code : 'unavailable';
      messenger.showSnackBar(SnackBar(content: Text(l.reviewError(code))));
      if (code != 'unavailable') ref.invalidate(selfieQueueProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final queue = ref.watch(selfieQueueProvider);
    final item = queue.valueOrNull?.items.firstOrNull;
    final compared =
        item == null ? null : ref.watch(selfieComparisonProvider(item.uid));
    if (item != null) {
      ref.listen(selfieComparisonProvider(item.uid), (_, next) {
        if (next is AsyncData && next.value == null) {
          ref.read(selfieQueueProvider.notifier).remove(item.uid);
        }
      });
    }
    final Widget body;
    Widget? actions;
    if (queue.isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (queue.hasError) {
      final error = queue.error;
      body = ReviewStatus.failed(
          denied: error is VerificationFailure && error.code == 'accessDenied',
          onRetry: () => ref.invalidate(selfieQueueProvider));
    } else if (item == null) {
      body = ReviewStatus(NoxStatus(
          icon: Icons.check_rounded,
          title: l.selfieEmptyTitle,
          body: l.selfieEmptyBody,
          actionLabel: l.reviewRefresh,
          onAction: () => ref.invalidate(selfieQueueProvider)));
    } else {
      final shown = compared!.isLoading ? null : compared.valueOrNull;
      body = _Comparison(
          key: ValueKey(item.uid),
          item: item,
          total: queue.requireValue.total,
          failed: compared.hasError && !compared.isLoading,
          shown: shown,
          onRetry: () => ref.invalidate(selfieComparisonProvider(item.uid)));
      actions = ReviewActions(
          onReject:
              _busy || shown == null ? null : () => _decide(item, shown, false),
          onApprove: _busy || shown == null || shown.photos.isEmpty
              ? null
              : () => _decide(item, shown, true),
          onLater: _busy || queue.requireValue.items.length < 2
              ? null
              : ref.read(selfieQueueProvider.notifier).later);
    }
    return Scaffold(
        appBar: AppBar(title: Text(l.selfieReviewTitle)),
        bottomNavigationBar: actions,
        body: NoxBackdrop(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: body))));
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison(
      {super.key,
      required this.item,
      required this.total,
      required this.failed,
      required this.shown,
      required this.onRetry});
  final WaitingSelfie item;
  final int total;
  final bool failed;
  final SelfieComparison? shown;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final shown = this.shown;
    final member = [
      item.name ?? l.reviewNoName,
      if (item.age != null) '${item.age}'
    ].join(', ');
    Widget captioned(String caption, ComparedPhoto photo) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _Picture(photo.bytes, '$caption: $member')),
          const SizedBox(height: 6),
          Text(caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: NoxPalette.muted)),
        ]);
    return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l.selfieCount(total),
              style: const TextStyle(color: NoxPalette.muted)),
          const SizedBox(height: 6),
          Text(member, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
              l.selfieExpected(
                  l.verifyPose(item.pose.fingers, item.pose.place)),
              style: const TextStyle(height: 1.45)),
          const SizedBox(height: 14),
          SizedBox(
              height: 270,
              child: failed
                  ? Center(
                      child: SingleChildScrollView(
                          child: Column(children: [
                      Text(l.reviewPhotoFailed, textAlign: TextAlign.center),
                      TextButton(
                          onPressed: onRetry, child: Text(l.reviewRetry)),
                    ])))
                  : shown == null
                      ? const Center(child: CircularProgressIndicator())
                      : Row(spacing: 10, children: [
                          Expanded(
                              child: captioned(l.verifySelfie, shown.selfie)),
                          Expanded(
                              child: shown.photos.isEmpty
                                  ? Center(
                                      child: Text(l.selfieNoPhotos,
                                          textAlign: TextAlign.center))
                                  : captioned(
                                      l.selfieProfile, shown.photos.first)),
                        ])),
          if ((shown?.photos.length ?? 0) > 1) ...[
            const SizedBox(height: 14),
            SizedBox(
                height: 120,
                child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: shown!.photos.length - 1,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => SizedBox(
                        width: 90,
                        child: _Picture(shown.photos[i + 1].bytes,
                            '${l.selfieProfile} ${i + 2}: $member')))),
          ],
          const SizedBox(height: 14),
          Text(l.selfieQuestion,
              style: Theme.of(context).textTheme.titleMedium),
        ]));
  }
}

class _Picture extends StatelessWidget {
  const _Picture(this.bytes, this.label);
  final Uint8List bytes;
  final String label;

  @override
  Widget build(BuildContext context) => Material(
      color: NoxPalette.card,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: () => PhotoZoom.open(context, bytes, label),
          child: SizedBox.expand(
              child: Image.memory(bytes,
                  fit: BoxFit.contain, semanticLabel: label))));
}
