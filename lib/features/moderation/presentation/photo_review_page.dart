import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../application/photo_review_controller.dart';
import '../data/photo_review_api.dart';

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
      final denied =
          error is PhotoReviewFailure && error.code == 'accessDenied';
      body = _Status(NoxStatus(
          icon: denied ? Icons.lock_outline : Icons.cloud_off_outlined,
          title: denied ? l.reviewDeniedTitle : l.reviewLoadFailed,
          body: denied ? l.reviewDeniedBody : null,
          actionLabel: denied ? null : l.reviewRetry,
          onAction: denied ? null : reload));
    } else if (item == null) {
      body = _Status(NoxStatus(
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
      actions = _Actions(
          onDecide: _busy || shown == null
              ? null
              : (approve) => _decide(item, shown.sha, approve),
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

class _Status extends StatelessWidget {
  const _Status(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Center(child: SingleChildScrollView(child: child));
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

class _Actions extends StatelessWidget {
  const _Actions({required this.onDecide, required this.onLater});
  final void Function(bool approve)? onDecide;
  final VoidCallback? onLater;

  // Large text shrinks to one line instead of breaking the word.
  static Widget _label(String text) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final decide = onDecide;
    return ColoredBox(
        color: NoxPalette.ground,
        child: SafeArea(
            top: false,
            child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(spacing: 10, children: [
                                Expanded(
                                    child: OutlinedButton(
                                        onPressed: decide == null
                                            ? null
                                            : () => decide(false),
                                        child: _label(l.reviewReject))),
                                Expanded(
                                    child: FilledButton(
                                        onPressed: decide == null
                                            ? null
                                            : () => decide(true),
                                        child: _label(l.reviewApprove))),
                              ]),
                              TextButton(
                                  onPressed: onLater,
                                  child: Text(l.reviewLater)),
                            ]))))));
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
                    onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) =>
                            _Zoom(photo: photo.value!, label: label)),
                    // Whole, never cropped: the edges are part of the decision.
                    child: Image.memory(bytes,
                        fit: BoxFit.contain, semanticLabel: label)));
  }
}

class _Zoom extends StatelessWidget {
  const _Zoom({required this.photo, required this.label});
  final ReviewedPhoto photo;
  final String label;

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
      backgroundColor: NoxPalette.ground,
      child: SafeArea(
          child: Stack(children: [
        Positioned.fill(
            child: InteractiveViewer(
                maxScale: 6,
                child: Image.memory(photo.bytes,
                    fit: BoxFit.contain, semanticLabel: label))),
        const Align(alignment: Alignment.topRight, child: CloseButton()),
      ])));
}
