import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../localization/app_localizations.dart';
import '../theme/nox_theme.dart';

/// Stands in for whatever could not be built: a whole screen or a small part
/// of one. It relies on nothing around it, as anything may be missing.
class BrokenView extends StatelessWidget {
  const BrokenView({super.key});

  @override
  Widget build(BuildContext context) {
    final l = Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('tr'));
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(builder: (context, box) {
        final page = box.maxHeight.isFinite && box.maxHeight >= 320;
        if (!page) {
          return Material(
              color: NoxPalette.card,
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(l.brokenPart,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: NoxType.style(500,
                          size: 14, height: 1.3, color: NoxPalette.muted))));
        }
        final router = GoRouter.maybeOf(context);
        return Material(
            color: NoxPalette.ground,
            child: SafeArea(
                child: Center(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(l.brokenTitle,
                                  style: NoxType.style(900,
                                      size: 34,
                                      height: 1.05,
                                      color: NoxPalette.text)),
                              const SizedBox(height: 12),
                              Text(l.brokenBody,
                                  style: NoxType.style(400,
                                      size: 16,
                                      height: 1.45,
                                      color: NoxPalette.muted)),
                              if (router != null) ...[
                                const SizedBox(height: 24),
                                FilledButton(
                                    onPressed: () => router.go('/home'),
                                    child: Text(l.brokenHome)),
                              ],
                            ])))));
      }),
    );
  }
}
