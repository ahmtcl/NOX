import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../application/membership_controller.dart';
import '../domain/membership.dart';
import 'packs.dart';
import 'plan_cards.dart';

/// Shown when a free member swipes without any swipes left: when the next ones
/// come, and which plans have no such wait.
class SwipeLimitPage extends ConsumerStatefulWidget {
  const SwipeLimitPage({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
          fullscreenDialog: true, builder: (_) => const SwipeLimitPage()));

  @override
  ConsumerState<SwipeLimitPage> createState() => _SwipeLimitPageState();
}

class _SwipeLimitPageState extends ConsumerState<SwipeLimitPage> {
  late final Timer _tick;
  bool _refreshed = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {});
      final locked =
          ref.read(membershipProvider).valueOrNull?.locked() ?? false;
      // The wait just ended: the page below should count again too.
      if (!locked && !_refreshed) {
        _refreshed = true;
        ref.read(membershipProvider.notifier).refresh();
      }
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final membership =
        ref.watch(membershipProvider).valueOrNull ?? const Membership();
    final now = DateTime.now();
    final close = Navigator.of(context).pop;
    return OpeningTheme(
        child: Scaffold(
            appBar: AppBar(
                leading: CloseButton(onPressed: close),
                title: const Text('Kaydırma hakkın')),
            body: NoxBackdrop(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: membership.locked(now)
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                        _Countdown(
                                            left: membership.refreshAt!
                                                .difference(now)),
                                        const SizedBox(height: 24),
                                        Text('Beklemek istemiyor musun?',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge),
                                        const SizedBox(height: 6),
                                        const Text(
                                            'Basic ve Deluxe’te kaydırma sınırı ve bekleme yok.',
                                            style: TextStyle(
                                                color: NoxPalette.muted,
                                                fontSize: 16,
                                                height: 1.4)),
                                        const SizedBox(height: 16),
                                        const PlanChooser(),
                                        const SizedBox(height: 24),
                                        Text('Ya da yalnızca bu seferlik',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge),
                                        const SizedBox(height: 12),
                                        const PackTile(Pack.swipes),
                                      ])
                                : NoxStatus(
                                    icon: Icons.refresh_rounded,
                                    title: 'Hakların yenilendi',
                                    body: 'Kaldığın yerden devam edebilirsin.',
                                    actionLabel: 'Keşfetmeye Devam Et',
                                    primary: true,
                                    onAction: close)))))));
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.left});
  final Duration left;

  @override
  Widget build(BuildContext context) {
    // Rounded up, so the last second reads 00:00:01 and not zero.
    final seconds = (left.inMilliseconds / 1000).ceil();
    String two(int n) => '$n'.padLeft(2, '0');
    final hours = seconds ~/ 3600, minutes = seconds ~/ 60 % 60;
    return NoxSlab(
        tone: NoxTone.tomato,
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Kaydırma hakkın doldu',
              style: NoxType.style(800, size: 22, color: NoxPalette.ground)),
          const SizedBox(height: 12),
          Semantics(
              label: 'Kalan süre $hours saat $minutes dakika',
              excludeSemantics: true,
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                      '${two(hours)}:${two(minutes)}:${two(seconds % 60)}',
                      style: NoxType.display(64, color: NoxPalette.ground)
                          .copyWith(fontFeatures: const [
                        FontFeature.tabularFigures()
                      ])))),
          const SizedBox(height: 12),
          Text(
              'Bu süre bitince ${Membership.freeSwipes} yeni hakkın olacak. Bu arada eşleşmelerinle konuşmaya devam edebilirsin.',
              style: NoxType.style(600,
                  size: 15, height: 1.4, color: NoxPalette.ground)),
        ]));
  }
}
