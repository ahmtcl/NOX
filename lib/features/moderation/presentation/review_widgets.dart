import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';

class ReviewStatus extends StatelessWidget {
  const ReviewStatus(NoxStatus this.child, {super.key})
      : denied = false,
        title = null,
        deniedBody = null,
        onRetry = null;
  const ReviewStatus.failed(
      {super.key,
      required this.denied,
      required this.onRetry,
      this.title,
      this.deniedBody})
      : child = null;
  final Widget? child;
  final bool denied;

  /// What could not be loaded; photos, unless something else is said.
  final String? title, deniedBody;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Center(
        child: SingleChildScrollView(
            child: child ??
                NoxStatus(
                    icon:
                        denied ? Icons.lock_outline : Icons.cloud_off_outlined,
                    title: denied
                        ? l.reviewDeniedTitle
                        : title ?? l.reviewLoadFailed,
                    body: denied ? deniedBody ?? l.reviewDeniedBody : null,
                    actionLabel: denied ? null : l.reviewRetry,
                    onAction: denied ? null : onRetry)));
  }
}

class ReviewActions extends StatelessWidget {
  const ReviewActions(
      {super.key,
      required this.onReject,
      required this.onApprove,
      required this.onLater});
  final VoidCallback? onReject, onApprove, onLater;

  // Large text shrinks to one line instead of breaking the word.
  static Widget _label(String text) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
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
                                        onPressed: onReject,
                                        child: _label(l.reviewReject))),
                                Expanded(
                                    child: FilledButton(
                                        onPressed: onApprove,
                                        child: _label(l.reviewApprove))),
                              ]),
                              TextButton(
                                  onPressed: onLater,
                                  child: Text(l.reviewLater)),
                            ]))))));
  }
}

class PhotoZoom extends StatelessWidget {
  const PhotoZoom({super.key, required this.bytes, required this.label});

  static void open(BuildContext context, Uint8List bytes, String label) =>
      showDialog<void>(
          context: context,
          builder: (_) => PhotoZoom(bytes: bytes, label: label));
  final Uint8List bytes;
  final String label;

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
      backgroundColor: NoxPalette.ground,
      child: SafeArea(
          child: Stack(children: [
        Positioned.fill(
            child: InteractiveViewer(
                maxScale: 6,
                child: Image.memory(bytes,
                    fit: BoxFit.contain, semanticLabel: label))),
        const Align(alignment: Alignment.topRight, child: CloseButton()),
      ])));
}
