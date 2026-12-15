import 'package:flutter/material.dart';

import '../../../splash/presentation/welcome_page.dart';

/// Scoped to introductory onboarding and profile setup.
class OpeningTheme extends StatelessWidget {
  const OpeningTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        brightness: Brightness.light,
        scaffoldBackgroundColor: WelcomePage.cream,
        colorScheme: theme.colorScheme.copyWith(
          brightness: Brightness.light,
          primary: WelcomePage.navy,
          secondary: WelcomePage.navy,
          surface: WelcomePage.cream,
          onSurface: WelcomePage.navy,
          onPrimary: Colors.white,
        ),
        textTheme: theme.textTheme
            .apply(bodyColor: WelcomePage.navy, displayColor: WelcomePage.navy),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
          backgroundColor: WelcomePage.navy,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 52),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        )),
        textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(foregroundColor: WelcomePage.navy)),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: WelcomePage.cream,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFFE5DAD3))),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: WelcomePage.navy)),
        ),
      ),
      child: child,
    );
  }
}
