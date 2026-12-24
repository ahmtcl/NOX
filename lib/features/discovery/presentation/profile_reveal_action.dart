import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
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

  /// Consent shows the member's own face too and cannot be taken back.
  Future<void> _consent() async {
    final key = widget.sessionKey;
    final agreed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Fotoğraflar açılsın mı?'),
                content: const Text(
                    'O da onaylarsa adınız ve fotoğraflarınız karşılıklı görünür. '
                    'Onayladığın ona söylenmez ve onayını geri alamazsın.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Vazgeç')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Onay Ver')),
                ]));
    if (agreed == true && mounted && widget.sessionKey == key) {
      await ref.read(profileRevealProvider(key).notifier).request();
    }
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
                  Text(
                      'Onayın kaydedildi. O da onaylarsa fotoğraflarınız açılır.')
                ])
              : _Panel(icon: Icons.lock_outline_rounded, children: [
                  const Text(
                      'Fotoğraflar yalnızca ikiniz de onaylarsanız açılır.'),
                  TextButton(
                      style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          foregroundColor: NoxPalette.lime),
                      onPressed: _consent,
                      child: const Text('Fotoğrafları Aç'))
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
