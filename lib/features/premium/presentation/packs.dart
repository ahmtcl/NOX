import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../application/membership_controller.dart';
import '../data/membership_api.dart';
import '../domain/membership.dart';

/// Something bought once, without a plan. Once the store products exist, the
/// store's own localized price replaces these.
class Pack {
  const Pack(this.name, this.price, this.body, this.icon, this.tone);
  final String name, price, body;
  final IconData icon;
  final NoxTone tone;

  static const boost = Pack(
      'Boost',
      '₺59,99',
      '1 saat boyunca öne çık. 3’lü ve 5’li paketi de var.',
      Icons.bolt_rounded,
      NoxTone.tomato);

  /// The sizes a boost is sold in, with what one of them then costs.
  static const boostSizes = [
    (name: '1 Boost', price: '₺59,99', each: null),
    (name: '3 Boost', price: '₺159,99', each: 'Tanesi ₺53,33'),
    (name: '5 Boost', price: '₺239,99', each: 'Tanesi ₺48,00'),
  ];
  static const specials = Pack('5 Özel İlgi', '₺99,99',
      'Planın olmasa da gönderebilirsin.', Icons.star_rounded, NoxTone.pink);
  static const swipes = Pack('5 Kaydırma', '₺99,99',
      'Süreyi beklemeden devam et.', Icons.swipe_rounded, NoxTone.cobalt);
}

/// Nothing is for sale yet, so every purchase ends here.
Future<void> showSaleClosed(BuildContext context, String name) =>
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
            child: SingleChildScrollView(
                child: NoxStatus(
                    icon: Icons.schedule_rounded,
                    title: 'Satış henüz açılmadı',
                    body:
                        '$name yakında buradan alınabilecek. Şu an hiçbir ücret alınmadı.',
                    actionLabel: 'Tamam',
                    primary: true,
                    onAction: () => Navigator.pop(context)))));

class PackTile extends StatelessWidget {
  const PackTile(this.pack, {super.key, this.status, this.onTap});
  final Pack pack;

  /// What the member already has, in place of the description.
  final String? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
          color: NoxPalette.card,
          borderRadius: BorderRadius.circular(NoxRadius.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: onTap ?? () => showSaleClosed(context, pack.name),
              child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    NoxIconDisc(pack.icon, size: 48, tone: pack.tone),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          // Large text moves the price under the name.
                          SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  spacing: 10,
                                  children: [
                                    Text(pack.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                    Text(pack.price,
                                        style: NoxType.style(800,
                                            size: 16, color: NoxPalette.text)),
                                  ])),
                          const SizedBox(height: 2),
                          Text(status ?? pack.body,
                              style: TextStyle(
                                  color: status == null
                                      ? NoxPalette.muted
                                      : NoxPalette.lime,
                                  height: 1.35)),
                        ])),
                  ])))));
}

/// All one-time purchases with what is left of each.
class PackList extends ConsumerWidget {
  const PackList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(membershipProvider).valueOrNull ?? const Membership();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PackTile(Pack.boost,
          status: m.boostLeft() != null
              ? 'Şu an öne çıkıyorsun.'
              : m.boosts > 0
                  ? '${m.boosts} Boost hakkın hazır.'
                  : null,
          onTap: () => showBoostSheet(context)),
      PackTile(Pack.specials,
          status: m.extraSpecials > 0
              ? 'Paketinden ${m.extraSpecials} tane kaldı.'
              : null),
      if (!m.paid)
        PackTile(Pack.swipes,
            status: m.extraSwipes > 0
                ? 'Paketinden ${m.extraSwipes} tane kaldı.'
                : null),
    ]);
  }
}

Future<void> showBoostSheet(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) =>
        const SafeArea(child: SingleChildScrollView(child: _BoostSheet())));

class _BoostSheet extends ConsumerStatefulWidget {
  const _BoostSheet();

  @override
  ConsumerState<_BoostSheet> createState() => _BoostSheetState();
}

class _BoostSheetState extends ConsumerState<_BoostSheet> {
  late final Timer _tick =
      Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  bool _busy = false;
  int _size = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await ref.read(membershipProvider.notifier).boost();
    } on BoostFailure catch (failure) {
      error = switch (failure.code) {
        'hidden' =>
          'Şu an Keşfet’te görünmüyorsun. Ayarlar’daki Görünürlük’ten “Herkese görün”ü seç.',
        'noBoost' => 'Kullanılabilir Boost hakkın yok.',
        _ => 'Boost başlatılamadı. Tekrar dene.'
      };
    } catch (_) {
      error = 'Boost başlatılamadı. Tekrar dene.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(membershipProvider).valueOrNull ?? const Membership();
    final left = m.boostLeft();
    final seconds = left == null ? 0 : (left.inMilliseconds / 1000).ceil();
    String two(int n) => '$n'.padLeft(2, '0');
    return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Align(
                  alignment: Alignment.centerLeft,
                  child: NoxIconDisc(Icons.bolt_rounded, tone: NoxTone.tomato)),
              const SizedBox(height: 20),
              Text(left == null ? 'Öne çık' : 'Öne çıkıyorsun',
                  style: Theme.of(context).textTheme.headlineMedium),
              if (left != null)
                Semantics(
                    label: 'Kalan süre ${(seconds / 60).ceil()} dakika',
                    excludeSemantics: true,
                    child: Text(
                        seconds >= 3600
                            ? '${seconds ~/ 3600}:${two(seconds ~/ 60 % 60)}:${two(seconds % 60)}'
                            : '${two(seconds ~/ 60)}:${two(seconds % 60)}',
                        style: NoxType.display(52, color: NoxPalette.lime))),
              const SizedBox(height: 10),
              const Text(
                  '1 saat boyunca, sana uygun kişilerin Keşfet’inde ilk sıralarda görünürsün. Kartında “Öne çıkan” yazar. Eşleşme garantisi vermez.',
                  style: TextStyle(
                      color: NoxPalette.muted, fontSize: 16, height: 1.4)),
              if (_error != null)
                Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!,
                        style: const TextStyle(color: NoxPalette.danger))),
              const SizedBox(height: 20),
              if (left != null)
                FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Tamam'))
              else if (m.boosts > 0)
                FilledButton(
                    onPressed: _busy ? null : _start,
                    child: Text(_busy
                        ? 'Başlatılıyor…'
                        : 'Şimdi Başlat (${m.boosts} hakkın var)'))
              else ...[
                for (final (i, size) in Pack.boostSizes.indexed)
                  _SizeTile(
                      name: size.name,
                      price: size.price,
                      each: size.each,
                      selected: i == _size,
                      onTap: () => setState(() => _size = i)),
                const SizedBox(height: 8),
                FilledButton(
                    onPressed: () =>
                        showSaleClosed(context, Pack.boostSizes[_size].name),
                    child: Text(
                        '${Pack.boostSizes[_size].name} Al · ${Pack.boostSizes[_size].price}')),
              ],
            ]));
  }
}

class _SizeTile extends StatelessWidget {
  const _SizeTile(
      {required this.name,
      required this.price,
      required this.each,
      required this.selected,
      required this.onTap});
  final String name, price;
  final String? each;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? NoxPalette.ground : NoxPalette.text;
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
            button: true,
            inMutuallyExclusiveGroup: true,
            checked: selected,
            child: Material(
                color: selected ? NoxPalette.lime : NoxPalette.raised,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                    onTap: onTap,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 14),
                        child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            children: [
                              Text.rich(TextSpan(children: [
                                TextSpan(
                                    text: name,
                                    style: NoxType.style(800,
                                        size: 17, color: ink)),
                                if (each != null)
                                  TextSpan(
                                      text: '   $each',
                                      style: NoxType.style(500,
                                          size: 14, color: ink)),
                              ])),
                              Text(price,
                                  style:
                                      NoxType.style(800, size: 17, color: ink)),
                            ]))))));
  }
}
