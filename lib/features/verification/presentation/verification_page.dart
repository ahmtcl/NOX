import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../../core/widgets/nox_verified.dart';
import '../../profile/application/profile_photo_controller.dart';
import '../application/verification_controller.dart';
import '../data/verification_api.dart';

/// The way in, on the member's own photo. It leaves once the mark is there.
class VerificationPill extends ConsumerWidget {
  const VerificationPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(verificationProvider).valueOrNull?.status;
    if (status == null || status == VerificationStatus.verified) {
      return const SizedBox.shrink();
    }
    return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.4,
        child: FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: NoxPalette.ground.withValues(alpha: .85),
                foregroundColor: NoxPalette.text,
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 16)),
            onPressed: () => context.push('/profile/verify'),
            icon: const ExcludeSemantics(child: NoxVerified(size: 16)),
            label: Text(AppLocalizations.of(context).verifyPill(status.name),
                maxLines: 1, overflow: TextOverflow.ellipsis)));
  }
}

/// A pose from the server, one picture from the front camera, then a wait.
class VerificationPage extends ConsumerStatefulWidget {
  const VerificationPage({super.key});

  @override
  ConsumerState<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends ConsumerState<VerificationPage> {
  SelfiePose? _pose;
  Uint8List? _selfie;
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on VerificationFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _error = failure.code;
        // These poses or pictures can no longer be used.
        if (const ['expired', 'waiting', 'verified'].contains(failure.code)) {
          _pose = null;
        }
        if (failure.code != 'unavailable') _selfie = null;
      });
      ref.invalidate(verificationProvider);
    } catch (_) {
      if (mounted) setState(() => _error = 'unavailable');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() => _run(() async {
        final pose = await ref.read(verificationApiProvider).start();
        if (mounted) setState(() => _pose = pose);
      });

  Future<void> _shoot() => _run(() async {
        final Uint8List? taken;
        try {
          taken = await ref.read(selfieCameraProvider)();
        } catch (_) {
          throw const VerificationFailure('camera');
        }
        if (taken == null) return;
        // Drops the place it was taken and everything else in the file.
        final clean = await ref.read(photoPreparerProvider)(taken);
        if (mounted) setState(() => _selfie = clean);
      });

  Future<void> _send() => _run(() async {
        await ref.read(verificationApiProvider).submit(_selfie!);
        ref.invalidate(verificationProvider);
        await ref.read(verificationProvider.future);
        if (!mounted) return;
        setState(() {
          _pose = null;
          _selfie = null;
        });
      });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final own = ref.watch(verificationProvider);
    final pose = _pose, selfie = _selfie;
    final status = own.valueOrNull?.status;
    final List<Widget> children;
    if (pose != null && selfie != null) {
      children = [
        NoxTitle(l.verifyLook),
        const SizedBox(height: 8),
        Text(l.selfieExpected(l.verifyPose(pose.fingers, pose.place)),
            style: const TextStyle(color: NoxPalette.muted, height: 1.45)),
        const SizedBox(height: 16),
        ClipRRect(
            borderRadius: BorderRadius.circular(NoxRadius.card),
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: Image.memory(selfie,
                    fit: BoxFit.contain, semanticLabel: l.verifySelfie))),
        const SizedBox(height: 18),
        FilledButton(
            onPressed: _busy ? null : _send,
            child: Text(_busy ? l.verifySending : l.verifySend)),
        const SizedBox(height: 8),
        TextButton(
            onPressed: _busy ? null : _shoot, child: Text(l.verifyRetake)),
      ];
    } else if (pose != null) {
      children = [
        NoxSlab(
            tone: NoxTone.forest,
            radius: BorderRadius.circular(40),
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(
                      child: SizedBox(
                          height: 200,
                          child: FittedBox(
                              child: Text('${pose.fingers}',
                                  style: NoxType.display(200,
                                      color: NoxTone.forest.ink))))),
                  const SizedBox(height: 12),
                  Text(l.verifyPose(pose.fingers, pose.place),
                      style: NoxType.style(800,
                          size: 22, height: 1.25, color: NoxTone.forest.ink)),
                ])),
        const SizedBox(height: 16),
        Text(l.verifyPoseBody,
            style: const TextStyle(color: NoxPalette.muted, height: 1.45)),
        const SizedBox(height: 18),
        FilledButton.icon(
            onPressed: _busy ? null : _shoot,
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(l.verifyShoot)),
      ];
    } else if (own.isLoading && !own.hasValue) {
      children = const [Center(child: CircularProgressIndicator())];
    } else {
      final settled = status == VerificationStatus.waiting ||
          status == VerificationStatus.verified;
      children = [
        const SizedBox(height: 12),
        const Align(
            alignment: Alignment.centerLeft,
            child: ExcludeSemantics(child: NoxVerified(size: 84))),
        const SizedBox(height: 24),
        NoxTitle(l.verifyHeadline((status ?? VerificationStatus.none).name)),
        const SizedBox(height: 10),
        Text(
            status == VerificationStatus.rejected
                ? l.verifyRejected(own.requireValue.reason ?? '')
                : l.verifyBody((status ?? VerificationStatus.none).name),
            style: const TextStyle(fontSize: 16, height: 1.45)),
        if (!settled) ...[
          const SizedBox(height: 16),
          Text(l.verifyPrivacy,
              style: const TextStyle(color: NoxPalette.muted, height: 1.45)),
          const SizedBox(height: 24),
          FilledButton(
              onPressed: _busy ? null : _start,
              child: Text(_busy ? l.verifyPreparing : l.verifyStart)),
        ],
      ];
    }
    return Scaffold(
        appBar: AppBar(title: Text(l.verifyTitle)),
        body: NoxBackdrop(
            child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ...children,
                              if (_error != null)
                                Padding(
                                    padding: const EdgeInsets.only(top: 14),
                                    child: Semantics(
                                        liveRegion: true,
                                        child: Text(l.verifyError(_error!),
                                            style: TextStyle(
                                                height: 1.45,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .error)))),
                            ]))))));
  }
}
