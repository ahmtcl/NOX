import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../application/hidden_chat_controller.dart';
import '../application/profile_reveal_controller.dart';
import '../application/three_questions_controller.dart';
import '../domain/discovery_session.dart';

class ProfileRevealAction extends ConsumerStatefulWidget {
  const ProfileRevealAction({super.key, required this.sessionKey});
  final ThreeQuestionsKey sessionKey;
  @override
  ConsumerState<ProfileRevealAction> createState() =>
      _ProfileRevealActionState();
}

class _ProfileRevealActionState extends ConsumerState<ProfileRevealAction> {
  bool _opened = false;
  @override
  void didUpdateWidget(ProfileRevealAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionKey != widget.sessionKey) _opened = false;
  }

  void _open() {
    if (!mounted || _opened) return;
    _opened = true;
    context
        .push(photoRevealLocation(widget.sessionKey))
        .whenComplete(() => _opened = false);
  }

  @override
  Widget build(BuildContext context) {
    final key = widget.sessionKey;
    final live = ref.watch(revealSessionProvider(key));
    ref.listen(revealSessionProvider(key), (previous, next) {
      if (previous?.valueOrNull?.status == DiscoverySessionStatus.hiddenChat &&
          next.valueOrNull?.status == DiscoverySessionStatus.revealed) _open();
    });
    ref.listen(profileRevealProvider(key), (_, next) {
      if (next.valueOrNull?.revealed == true) _open();
    });
    ref.listen(
        hiddenChatProvider(key)
            .select((chat) => chat.valueOrNull?.messages.length),
        (previous, next) {
      if (previous != null && next != null && next > previous) {
        ref.read(profileRevealProvider(key).notifier).refreshProgress();
      }
    });
    final state = ref.watch(profileRevealProvider(key));
    if (live.hasError ||
        live.valueOrNull?.status == DiscoverySessionStatus.closed)
      return const SizedBox.shrink();
    return state.when(
      loading: () => const _Panel(
          icon: Icons.lock_outline_rounded,
          children: [TextButton(onPressed: null, child: Text('Yükleniyor…'))]),
      error: (_, __) => _Panel(icon: Icons.lock_outline_rounded, children: [
        const Text('İstek durumuna erişilemedi.'),
        TextButton(
            onPressed: () => ref.invalidate(profileRevealProvider(key)),
            child: const Text('Tekrar dene'))
      ]),
      data: (value) => value.revealed ||
              live.valueOrNull?.status == DiscoverySessionStatus.revealed
          ? _Panel(icon: Icons.lock_open_rounded, children: [
              FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: NoxPalette.lime,
                      foregroundColor: NoxPalette.ground,
                      minimumSize: const Size(double.infinity, 54)),
                  onPressed: _open,
                  child: const Text('Profili Gör'))
            ])
          : value.requested
              ? const _Panel(icon: Icons.hourglass_top_rounded, children: [
                  Text('Seçimin kaydedildi. O da isterse profilleriniz açılır.')
                ])
              : !value.canRequest
                  ? _Panel(icon: Icons.lock_outline_rounded, children: [
                      Text('Fotoğraflar konuştukça açılır. '
                          'Sen ${value.ownMessages}/${value.requiredMessages} · '
                          'O ${value.otherMessages}/${value.requiredMessages} mesaj'),
                      const SizedBox(height: 8),
                      Row(children: [
                        for (final (index, sent) in [
                          value.ownMessages,
                          value.otherMessages
                        ].indexed) ...[
                          if (index > 0) const SizedBox(width: 12),
                          Expanded(
                              child: NoxSteps(
                                  done: sent, total: value.requiredMessages)),
                        ]
                      ]),
                    ])
                  : _Panel(icon: Icons.lock_open_rounded, children: [
                      const Text('Yeterince konuştunuz. Hazırsan sen de iste.'),
                      const SizedBox(height: 8),
                      FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: NoxPalette.lime,
                              foregroundColor: NoxPalette.ground,
                              minimumSize: const Size(double.infinity, 54)),
                          onPressed: () => ref
                              .read(profileRevealProvider(key).notifier)
                              .request(),
                          child: const Text('Görmek İstiyorum',
                              textAlign: TextAlign.center)),
                    ]),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.icon, required this.children});
  final IconData icon;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => NoxCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Icon(icon, size: 22),
        const SizedBox(width: 12),
        Expanded(
            child: DefaultTextStyle.merge(
                style: const TextStyle(fontSize: 14, height: 1.35),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: children))),
      ]));
}
