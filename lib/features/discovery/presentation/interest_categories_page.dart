import 'package:flutter/material.dart';

import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../splash/presentation/welcome_page.dart';

/// Read-only category catalogue. No category-to-profile mapping is inferred.
class InterestCategoriesPage extends StatelessWidget {
  const InterestCategoriesPage({super.key});
  static const categories = [
    'Seyahat',
    'Sanat',
    'Müzik',
    'Doğa',
    'Film',
    'Kitap',
    'Spor',
    'Yemek'
  ];

  @override
  Widget build(BuildContext context) => OpeningTheme(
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
              final width =
                  (constraints.maxWidth - (columns - 1) * 12) / columns;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                for (final category in categories)
                  SizedBox(
                      width: width,
                      child: Semantics(
                        label: '$category. Görsel bekleniyor',
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 120),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                              color: const Color(0xFFEDE9F1),
                              borderRadius: BorderRadius.circular(16)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(category,
                                    style: const TextStyle(
                                        color: WelcomePage.navy, fontSize: 18)),
                                const SizedBox(height: 24),
                                const Text('Görsel bekleniyor',
                                    style: TextStyle(
                                        color: WelcomePage.navy, fontSize: 12)),
                              ]),
                        ),
                      )),
              ]);
            }),
          )),
        )),
      ));
}
