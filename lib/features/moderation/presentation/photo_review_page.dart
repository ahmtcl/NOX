import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../application/photo_review_controller.dart';
import '../data/photo_review_api.dart';
import 'review_widgets.dart';

/// Held photos, one after another, for administrators.
class PhotoReviewPage extends ConsumerStatefulWidget {
  const PhotoReviewPage({super.key});

  @override
  ConsumerState<PhotoReviewPage> createState() => _PhotoReviewPageState();
}

class _PhotoReviewPageState extends ConsumerState<PhotoReviewPage> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action,
      {String? done, VoidCallback? undo}) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    messenger.hideCurrentSnackBar();
    try {
      await action();
      if (mounted && done != null) {
        messenger.showSnackBar(SnackBar(
            content: Text(done),
            action: undo == null
                ? null
                : SnackBarAction(label: l.reviewUndo, onPressed: undo)));
      }
    } on Object catch (error) {
      if (!mounted) return;
      final code = error is PhotoReviewFailure ? error.code : 'unavailable';
      messenger.showSnackBar(SnackBar(content: Text(l.reviewError(code))));
      // Someone replaced or decided it meanwhile; look at what is left.
      if (code != 'unavailable') ref.invalidate(photoQueueProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _decide(WaitingPhoto item, String sha, bool approve) {
    final l = AppLocalizations.of(context);
    final queue = ref.read(photoQueueProvider.notifier);
    _run(() => queue.decide(item, sha, approve),
        done: approve ? l.reviewApproved : l.reviewRejected, undo: () {
      // The page may be gone while the message is still on screen.
      if (mounted) _run(() => queue.undo(item, sha));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final queue = ref.watch(photoQueueProvider);
    final item = queue.valueOrNull?.items.firstOrNull;
    final photo =
        item == null ? null : ref.watch(reviewedPhotoProvider(item.id));
    if (item != null) {
      ref.listen(reviewedPhotoProvider(item.id), (_, next) {
        if (next is AsyncData && next.value == null) {
          ref.read(photoQueueProvider.notifier).remove(item.id);
        }
      });
    }
    void reload() => ref.invalidate(photoQueueProvider);
    final Widget body;
    Widget? actions;
    if (queue.isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (queue.hasError) {
      final error = queue.error;
      body = ReviewStatus.failed(
          denied: error is PhotoReviewFailure && error.code == 'accessDenied',
          onRetry: reload);
    } else if (item == null) {
      body = ReviewStatus(NoxStatus(
          icon: Icons.check_rounded,
          title: l.reviewEmptyTitle,
          body: l.reviewEmptyBody,
          actionLabel: l.reviewRefresh,
          onAction: reload));
    } else {
      body = _Waiting(
          key: ValueKey(item.id),
          item: item,
          total: queue.requireValue.total,
          photo: photo!,
          onRetry: () => ref.invalidate(reviewedPhotoProvider(item.id)));
      // Nothing can be decided about a picture that is not on screen.
      final shown = photo.isLoading ? null : photo.valueOrNull;
      actions = ReviewActions(
          onReject: _busy || shown == null
              ? null
              : () => _decide(item, shown.sha, false),
          onApprove: _busy || shown == null
              ? null
              : () => _decide(item, shown.sha, true),
          onLater: _busy || queue.requireValue.items.length < 2
              ? null
              : ref.read(photoQueueProvider.notifier).later);
    }
    return Scaffold(
        appBar: AppBar(title: Text(l.reviewTitle)),
        // Down here, so a message never lies on top of the buttons.
        bottomNavigationBar: actions,
        body: NoxBackdrop(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: body))));
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting(
      {super.key,
      required this.item,
      required this.total,
      required this.photo,
      required this.onRetry});
  final WaitingPhoto item;
  final int total;
  final AsyncValue<ReviewedPhoto?> photo;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final member = [
      item.name ?? l.reviewNoName,
      if (item.age != null) '${item.age}'
    ].join(', ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
          child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l.reviewCount(total),
                            style: const TextStyle(color: NoxPalette.muted)),
                        const SizedBox(height: 6),
                        Text(l.reviewReason(item.reason),
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 14),
                        SizedBox(
                            height: (box.maxHeight - 150).clamp(240, 620),
                            child: _Picture(
                                photo: photo,
                                label: l.reviewPhotoOf(member),
                                onRetry: onRetry)),
                        const SizedBox(height: 12),
                        Text(member,
                            style: Theme.of(context).textTheme.titleMedium),
                      ])))),
    ]);
  }
}

class _Picture extends StatelessWidget {
  const _Picture(
      {required this.photo, required this.label, required this.onRetry});
  final AsyncValue<ReviewedPhoto?> photo;
  final String label;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final bytes = photo.valueOrNull?.bytes;
    return Material(
        color: NoxPalette.card,
        borderRadius: BorderRadius.circular(NoxRadius.card),
        clipBehavior: Clip.antiAlias,
        child: photo.hasError && !photo.isLoading
            ? Center(
                child: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(l.reviewPhotoFailed, textAlign: TextAlign.center),
                TextButton(onPressed: onRetry, child: Text(l.reviewRetry)),
              ])))
            : photo.isLoading || bytes == null
                ? const Center(child: CircularProgressIndicator())
                : InkWell(
                    onTap: () => PhotoZoom.open(context, bytes, label),
                    // Whole, never cropped: the edges are part of the decision.
                    child: Image.memory(bytes,
                        fit: BoxFit.contain, semanticLabel: label)));
  }
}
