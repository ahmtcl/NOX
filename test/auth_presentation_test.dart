import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/firebase_options.dart';
import 'package:nox/features/auth/presentation/login_page.dart';
import 'package:nox/features/auth/presentation/register_page.dart';
import 'package:nox/features/auth/presentation/widgets/auth_scaffold.dart';

class _Auth extends AuthController {
  final calls = <String>[];
  @override
  AuthState build() => const AuthState.unauthenticated();
  void emit(AuthState value) => state = value;
  @override
  Future<void> signIn(String email, String password) async {
    calls.add('$email|$password');
    state = const AuthState.loading();
  }

  @override
  Future<void> signInWithGoogle() async {
    calls.add('google');
  }

  @override
  Future<void> signInWithApple() async {
    calls.add('apple');
  }

  @override
  Future<void> register(String email, String password) async {
    calls.add('register|$email|$password');
  }
}

Future<(_Auth, GoRouter)> _open(WidgetTester tester,
    {bool register = false,
    bool keyboard = false,
    bool apple = true,
    bool google = true}) async {
  final auth = _Auth();
  final router = GoRouter(
      initialLocation: register ? '/auth/register' : '/auth/login',
      routes: [
        GoRoute(path: '/auth/login', builder: (_, __) => const LoginPage()),
        GoRoute(
            path: '/auth/register', builder: (_, __) => const RegisterPage()),
        for (final path in [
          '/auth/forgot-password',
          '/auth/verify-email',
          '/profile/setup'
        ])
          GoRoute(path: path, builder: (_, __) => Scaffold(body: Text(path))),
      ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() => auth),
        appleSignInAvailableProvider.overrideWithValue(apple),
        googleSignInAvailableProvider.overrideWithValue(google),
      ],
      child: MaterialApp.router(
        theme: NoxTheme.dark,
        routerConfig: router,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                viewInsets: keyboard
                    ? const EdgeInsets.only(bottom: 200)
                    : EdgeInsets.zero,
                textScaler: keyboard
                    ? const TextScaler.linear(1.6)
                    : TextScaler.noScaling),
            child: child!),
      )));
  await tester.pumpAndSettle();
  return (auth, router);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  for (final register in [false, true]) {
    testWidgets('${register ? 'register' : 'login'} shows the NOX wordmark',
        (tester) async {
      await _open(tester, register: register);
      expect(find.text('NOX'), findsOneWidget);
    });
    testWidgets(
        '${register ? 'register' : 'login'} social callbacks and loading remain intact',
        (tester) async {
      final (auth, _) = await _open(tester, register: register);
      final l = AppLocalizations(const Locale('tr'));
      await _tap(tester, find.text(l.continueWithGoogle));
      await _tap(tester, find.text(l.continueWithApple));
      expect(auth.calls, ['google', 'apple']);
      auth.emit(const AuthState.loading());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      final buttons = tester.widgetList<ButtonStyleButton>(
          find.byWidgetPredicate((widget) => widget is OutlinedButton));
      expect(buttons.where((button) => button.onPressed == null).length,
          register ? 3 : 2);
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      auth.emit(const AuthState.error('networkError'));
      await tester.pumpAndSettle();
      expect(find.text(l.authError('networkError')), findsOneWidget);
    });
    testWidgets(
        '${register ? 'register' : 'login'} remains scrollable with keyboard and large text',
        (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _open(tester, register: register, keyboard: true);
      final l = AppLocalizations(const Locale('tr'));
      await tester.ensureVisible(find.text(l.continueWithApple));
      await tester.pumpAndSettle();
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text(l.continueWithApple)).bottom,
          lessThanOrEqualTo(280));
    });
  }
  for (final register in [false, true]) {
    testWidgets(
        '${register ? 'register' : 'login'} hides Google where it cannot work',
        (tester) async {
      await _open(tester, register: register, google: false);
      final l = AppLocalizations(const Locale('tr'));
      expect(find.text(l.continueWithGoogle), findsNothing);
      expect(find.text(l.continueWithApple), findsOneWidget);
    });
  }
  test('Google is offered on iPhone only with a client of its own', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    bool offered(TargetPlatform platform) {
      debugDefaultTargetPlatformOverride = platform;
      final container = ProviderContainer();
      addTearDown(container.dispose);
      return container.read(googleSignInAvailableProvider);
    }

    expect(offered(TargetPlatform.android), isTrue);
    expect(offered(TargetPlatform.iOS),
        DefaultFirebaseOptions.ios.iosClientId != null);
  });
  testWidgets('login validates email and required password before calling auth',
      (tester) async {
    final (auth, _) = await _open(tester);
    final l = AppLocalizations(const Locale('tr'));
    await _tap(tester, find.text('Oturum Aç'));
    await tester.pumpAndSettle();
    expect(auth.calls, isEmpty);
    expect(find.text(l.requiredField), findsNWidgets(2));
    await tester.enterText(find.byType(TextFormField).first, 'invalid');
    await _tap(tester, find.text('Oturum Aç'));
    await tester.pumpAndSettle();
    expect(auth.calls, isEmpty);
    expect(find.text(l.invalidEmail), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'a@example.com');
    await tester.enterText(find.byType(TextFormField).last, 'password');
    await _tap(tester, find.text('Oturum Aç'));
    expect(auth.calls, ['a@example.com|password']);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
  });
  testWidgets(
      'password visibility, autofill, and forgot-password route remain available',
      (tester) async {
    final (_, router) = await _open(tester);
    final field = tester.widget<AuthTextField>(find.byType(AuthTextField).last);
    expect(field.obscureText, isTrue);
    expect(field.autofillHints, contains(AutofillHints.password));
    await _tap(tester, find.byTooltip('Şifreyi göster'));
    expect(
        tester
            .widget<AuthTextField>(find.byType(AuthTextField).last)
            .obscureText,
        isFalse);
    await _tap(
        tester, find.text(AppLocalizations(const Locale('tr')).forgotPassword));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path,
        '/auth/forgot-password');
  });
  testWidgets('auth mode links retain register and login routes',
      (tester) async {
    final (_, router) = await _open(tester);
    final l = AppLocalizations(const Locale('tr'));
    await _tap(tester, find.text(l.register));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/auth/register');
    await _tap(tester, find.text(l.login));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/auth/login');
  });
  testWidgets('e-mail registration validates before creating an account',
      (tester) async {
    final (auth, _) = await _open(tester, register: true);
    final l = AppLocalizations(const Locale('tr'));
    expect(find.byType(TextFormField), findsNothing);
    await _tap(tester, find.text(l.continueWithEmail));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(3));
    final submit = find.byType(FilledButton);
    await tester.enterText(fields.at(0), 'a@example.com');
    await tester.enterText(fields.at(1), 'short');
    await tester.enterText(fields.at(2), 'short');
    await _tap(tester, submit);
    await tester.pumpAndSettle();
    expect(auth.calls, isEmpty);
    await tester.enterText(fields.at(1), 'Guclu-Sifre-42');
    await tester.enterText(fields.at(2), 'Guclu-Sifre-43');
    await _tap(tester, submit);
    await tester.pumpAndSettle();
    expect(auth.calls, isEmpty);
    await tester.enterText(fields.at(2), 'Guclu-Sifre-42');
    await _tap(tester, submit);
    await tester.pumpAndSettle();
    expect(auth.calls, ['register|a@example.com|Guclu-Sifre-42']);
  });
  for (final register in [false, true]) {
    testWidgets('Apple is hidden where it cannot work (register: $register)',
        (tester) async {
      await _open(tester, register: register, apple: false);
      final l = AppLocalizations(const Locale('tr'));
      expect(find.text(l.continueWithApple), findsNothing);
      expect(find.text(l.continueWithGoogle), findsOneWidget);
    });
  }
  for (final register in [false, true]) {
    testWidgets(
        '${register ? 'register' : 'login'} still follows verified and unverified auth outcomes',
        (tester) async {
      final (auth, router) = await _open(tester, register: register);
      const user =
          AuthUser(id: 'a', email: 'a@example.com', emailVerified: false);
      auth.emit(const AuthState.verificationRequired(user));
      await tester.pumpAndSettle();
      expect(
          router.routeInformationProvider.value.uri.path, '/auth/verify-email');
      router.go(register ? '/auth/register' : '/auth/login');
      await tester.pumpAndSettle();
      auth.emit(const AuthState.authenticated(user));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/profile/setup');
    });
  }
}
