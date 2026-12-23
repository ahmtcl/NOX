import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../splash/presentation/welcome_page.dart';
import '../application/discovery_controller.dart';
import '../domain/common_ground.dart';

/// Picks the interest that filters discovery. A second tap clears it.
class InterestCategoriesPage extends ConsumerWidget {
  const InterestCategoriesPage({super.key});
  static final categories = interestCategories.keys.toList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(discoveryInterestProvider);
    return OpeningTheme(
        child: Scaffold(
      appBar: AppBar(
          backgroundColor: WelcomePage.cream,
          foregroundColor: WelcomePage.navy,
          title: const Text('İlgi Alanları',
              style: TextStyle(fontFamily: 'serif'))),
      body: SafeArea(
          child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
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
                      'Bir ilgi alanı seç, Keşfet’te o ilgiyi paylaşan kişileri gör.'),
                  const SizedBox(height: 16),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    for (final category in categories)
                      SizedBox(
                          width: width,
                          child: Semantics(
                            button: true,
                            selected: category == selected,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () {
                                ref
                                    .read(discoveryInterestProvider.notifier)
                                    .state = category ==
                                        selected
                                    ? null
                                    : category;
                                Navigator.of(context).maybePop();
                              },
                              child: Container(
                                constraints:
                                    const BoxConstraints(minHeight: 120),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                    color: const Color(0xFFEDE9F1),
                                    border: Border.all(
                                        color: category == selected
                                            ? WelcomePage.navy
                                            : Colors.transparent),
                                    borderRadius: BorderRadius.circular(16)),
                                child: Text(category,
                                    style: const TextStyle(
                                        color: WelcomePage.navy, fontSize: 18)),
                              ),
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
