import 'package:flutter/material.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../domain/membership.dart';

/// The two plans on offer. Prices are examples until the store products exist;
/// then the store's own localized price replaces them.
class PlanOffer {
  const PlanOffer(
      this.plan, this.name, this.price, this.pitch, this.tone, this.features);
  final MembershipPlan plan;
  final String name, price, pitch;
  final NoxTone tone;
  final List<String> features;

  static const basic = PlanOffer(MembershipPlan.basic, 'Basic', '₺149,99',
      'Beklemeden keşfet.', NoxTone.lilac, [
    'Sınırsız kaydırma, 12 saat bekleme yok',
    'Son “Geç”ini geri alma',
    'Günde 1 Özel İlgi',
  ]);
  static const deluxe = PlanOffer(MembershipPlan.deluxe, 'Deluxe', '₺299,99',
      'Kimin ilgilendiğini de gör.', NoxTone.lime, [
    'Basic’teki her şey',
    'Sana ilgi gösterenleri görme',
    'Günde 1 yerine 5 Özel İlgi',
  ]);
  static const all = [basic, deluxe];
}

/// Both plans, one of them chosen, and the button that goes on with it.
class PlanChooser extends StatefulWidget {
  const PlanChooser({super.key, this.current = MembershipPlan.free});
  final MembershipPlan current;

  @override
  State<PlanChooser> createState() => _PlanChooserState();
}

class _PlanChooserState extends State<PlanChooser> {
  PlanOffer _chosen = PlanOffer.deluxe;

  void _continue() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
          child: SingleChildScrollView(
              child: NoxStatus(
                  icon: Icons.schedule_rounded,
                  title: 'Satış henüz açılmadı',
                  body:
                      '${_chosen.name} planını yakında buradan alabileceksin. Şu an hiçbir ücret alınmadı.',
                  actionLabel: 'Tamam',
                  primary: true,
                  onAction: () => Navigator.pop(context)))));

  @override
  Widget build(BuildContext context) {
    final owned = _chosen.plan == widget.current;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final offer in PlanOffer.all) ...[
        _PlanCard(
            offer: offer,
            chosen: offer == _chosen,
            current: offer.plan == widget.current,
            onTap: () => setState(() => _chosen = offer)),
        const SizedBox(height: 12),
      ],
      const Text(
          'Fiyatlar örnektir, satış açılınca kesinleşir. Abonelik her ay yenilenir, istediğin zaman iptal edebilirsin.',
          style:
              TextStyle(color: NoxPalette.muted, fontSize: 13, height: 1.45)),
      const SizedBox(height: 16),
      FilledButton(
          onPressed: owned ? null : _continue,
          child: Text(owned
              ? '${_chosen.name} planındasın'
              : '${_chosen.name} ile Devam Et')),
    ]);
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard(
      {required this.offer,
      required this.chosen,
      required this.current,
      required this.onTap});
  final PlanOffer offer;
  final bool chosen, current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = offer.tone.ink;
    return Semantics(
        button: true,
        selected: chosen,
        child: NoxSlab(
            tone: offer.tone,
            onTap: onTap,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                        child: Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.end,
                            children: [
                          Text(offer.name,
                              style: NoxType.display(30, color: ink)),
                          Text.rich(TextSpan(
                              text: offer.price,
                              style: NoxType.style(800, size: 20, color: ink),
                              children: [
                                TextSpan(
                                    text: ' / ay',
                                    style: NoxType.style(600,
                                        size: 14, color: ink))
                              ])),
                        ])),
                    Icon(
                        chosen
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 28,
                        color: ink),
                  ]),
                  const SizedBox(height: 4),
                  Text(current ? 'Şu anki planın' : offer.pitch,
                      style: NoxType.style(600, size: 15, color: ink)),
                  const SizedBox(height: 10),
                  for (final feature in offer.features)
                    Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.check_rounded, size: 20, color: ink),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text(feature,
                                      style: NoxType.style(500,
                                          size: 15, height: 1.3, color: ink))),
                            ])),
                ])));
  }
}
