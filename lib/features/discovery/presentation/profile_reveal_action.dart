import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
    final state = ref.watch(profileRevealProvider(key));
    if (live.hasError ||
        live.valueOrNull?.status == DiscoverySessionStatus.closed)
      return const SizedBox.shrink();
    return state.when(
      loading: () =>
          const TextButton(onPressed: null, child: Text('Yükleniyor…')),
      error: (_, __) => Column(children: [
        const Text('İstek durumuna erişilemedi.'),
        TextButton(
            onPressed: () => ref.invalidate(profileRevealProvider(key)),
            child: const Text('Tekrar dene'))
      ]),
      data: (value) => value.revealed ||
              live.valueOrNull?.status == DiscoverySessionStatus.revealed
          ? TextButton(onPressed: _open, child: const Text('Profili Gör'))
          : value.requested
              ? const Text('Seçimin kaydedildi.')
              : TextButton(
                  onPressed: () =>
                      ref.read(profileRevealProvider(key).notifier).request(),
                  child: const Text('Görmek İstiyorum')),
    );
  }
}
