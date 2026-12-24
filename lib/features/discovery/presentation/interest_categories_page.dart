import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../application/discovery_controller.dart';
import '../domain/common_ground.dart';

/// Picks the interest that filters discovery. A second tap clears it.
class InterestCategoriesPage extends ConsumerWidget {
  const InterestCategoriesPage({super.key});
  static final categories = interestCategories.keys.toList();
  static const _looks = <String, (IconData, NoxTone)>{
    'Seyahat': (Icons.flight_takeoff_rounded, NoxTone.cobalt),
    'Sanat': (Icons.palette_outlined, NoxTone.tomato),
    'Müzik': (Icons.headphones_rounded, NoxTone.lilac),
    'Doğa': (Icons.forest_outlined, NoxTone.forest),
    'Film': (Icons.movie_outlined, NoxTone.pink),
    'Kitap': (Icons.menu_book_rounded, NoxTone.lime),
    'Spor': (Icons.directions_run_rounded, NoxTone.tomato),
    'Yemek': (Icons.restaurant_rounded, NoxTone.lilac),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(discoveryInterestProvider);
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(title: const Text('İlgi Alanları')),
      body: SafeArea(
          child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
            child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: LayoutBuilder(builder: (context, constraints) {
            final columns =
                MediaQuery.textScalerOf(context).scale(14) > 21 ? 1 : 2;
            final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                      'Bir ilgi alanı seç, Keşfet’te o ilgiyi paylaşan kişileri gör.',
                      style: TextStyle(color: NoxPalette.muted, height: 1.45)),
                  const SizedBox(height: 16),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    for (final category in categories)
                      SizedBox(
                          width: width,
                          child: Semantics(
                            button: true,
                            selected: category == selected,
                            child: NoxSlab(
                              tone: _looks[category]?.$2 ?? NoxTone.lilac,
                              padding: const EdgeInsets.all(18),
                              onTap: () {
                                ref
                                    .read(discoveryInterestProvider.notifier)
                                    .state = category ==
                                        selected
                                    ? null
                                    : category;
                                Navigator.of(context).maybePop();
                              },
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Icon(
                                              _looks[category]?.$1 ??
                                                  Icons.interests_outlined,
                                              size: 30),
                                          if (category == selected)
                                            const Icon(
                                                Icons.check_circle_rounded,
                                                size: 22),
                                        ]),
                                    const SizedBox(height: 34),
                                    Text(category,
                                        style: NoxType.display(25,
                                            color: _looks[category]?.$2.ink)),
                                  ]),
                            ),
                          )),
                  ])
                ]);
          }),
        )),
      )),
    ));
  }
}
