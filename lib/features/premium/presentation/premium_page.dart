import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../profile/presentation/personal_profile_page.dart';
import '../application/membership_controller.dart';
import '../domain/membership.dart';
import 'packs.dart';
import 'plan_cards.dart';

/// What is free, what each plan adds and what it costs, on one page.
class PremiumPage extends ConsumerWidget {
  const PremiumPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membership = ref.watch(membershipProvider);
    final plan = membership.valueOrNull?.plan ?? MembershipPlan.free;
    return PersonalProfileFrame(title: 'Premium', children: [
      const NoxTitle('Beklemeden keşfet'),
      const SizedBox(height: 14),
      membership.when(
          skipLoadingOnRefresh: false,
          loading: () => const Center(
              child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator())),
          error: (_, __) => NoxCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Text('Planın şu an gösterilemiyor.'),
                    TextButton(
                        onPressed: () => ref.invalidate(membershipProvider),
                        child: const Text('Tekrar dene'))
                  ])),
          data: (m) => _Current(membership: m)),
      const SizedBox(height: 14),
      PlanChooser(current: plan),
      const SizedBox(height: 28),
      Text('Tek seferlik', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      const Text('Plan almadan, yalnızca ihtiyacın olunca.',
          style: TextStyle(color: NoxPalette.muted, height: 1.4)),
      const SizedBox(height: 12),
      const PackList(),
      const SizedBox(height: 28),
      Text('Yan yana', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      const _Comparison(),
      const SizedBox(height: 14),
      const ProfileInfoCard(
          title: 'Herkes için ücretsiz',
          value:
              'Eşleşme, üç soru, sohbet ve fotoğraf açma ücretli değildir. Hiçbir plan fotoğrafları erken açmaz, tahmin hakkını artırmaz.'),
    ]);
  }
}

class _Current extends StatelessWidget {
  const _Current({required this.membership});
  final Membership membership;

  @override
  Widget build(BuildContext context) {
    final m = membership;
    final text = switch (m.plan) {
      MembershipPlan.free => m.locked()
          ? 'Kaydırma hakkın doldu.'
          : m.left() == null
              ? 'Kaydırma hakkın sınırlı.'
              : '${m.left()} kaydırma hakkın kaldı.',
      _ => 'Kaydırman sınırsız. Bugün ${m.specials} Özel İlgi hakkın var.'
    };
    final name = switch (m.plan) {
      MembershipPlan.free => 'Ücretsiz',
      MembershipPlan.basic => PlanOffer.basic.name,
      MembershipPlan.deluxe => PlanOffer.deluxe.name,
    };
    return NoxCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Planın: $name', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 4),
      Text(text, style: const TextStyle(color: NoxPalette.muted, height: 1.4)),
    ]));
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison();
  static const _rows = [
    ('Kaydırma', '${Membership.freeSwipes} hak', 'Sınırsız', 'Sınırsız'),
    ('Hak bitince', '12 saat ara', 'Ara yok', 'Ara yok'),
    ('Filtreler', 'Yakınlık', '+ Yaş, şehir, ilgi', 'Hepsi'),
    ('Boost', 'Satın al', 'Satın al', 'Ayda 1 hediye'),
    ('“Geç”i geri alma', 'Yok', 'Var', 'Var'),
    ('Özel İlgi', 'Satın al', 'Günde 1', 'Günde 5'),
    ('Seninle ilgilenenleri görme', 'Yok', 'Yok', 'Var'),
    ('Başka şehirde keşfet', 'Yok', 'Yok', 'Var'),
    ('Görünmezlik', 'Yok', 'Yok', 'Var'),
  ];

  @override
  Widget build(BuildContext context) {
    TableRow row((String, String, String, String) r, {bool head = false}) =>
        TableRow(children: [
          for (final (index, text) in [r.$1, r.$2, r.$3, r.$4].indexed)
            Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Text(text,
                    textAlign: index == 0 ? TextAlign.start : TextAlign.center,
                    style: NoxType.style(head ? 800 : 500,
                        size: 13,
                        height: 1.25,
                        color: index == 0 || text == 'Yok'
                            ? NoxPalette.muted
                            : NoxPalette.text))),
        ]);
    return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: NoxCard(
            padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
            child: Table(
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                columnWidths: const {0: FlexColumnWidth(1.35)},
                border: const TableBorder(
                    horizontalInside: BorderSide(color: NoxPalette.line)),
                children: [
                  row(('', 'Ücretsiz', 'Basic', 'Deluxe'), head: true),
                  for (final r in _rows) row(r)
                ])));
  }
}
