import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/app.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/onboarding/application/onboarding_providers.dart';
import 'package:nox/features/onboarding/data/onboarding_completion_store.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/splash/presentation/splash_page.dart';
import 'package:nox/features/splash/presentation/welcome_page.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/interest/application/interest_controller.dart';
import 'package:nox/features/interest/domain/interest_repository.dart';

const _user = AuthUser(id: 'a', email: 'a@example.com', emailVerified: true);

class _Auth extends AuthController {
  _Auth(this.initial);
  final AuthState initial;
  @override
  AuthState build() => initial;
  void resolve(AuthState next) => state = next;
}

class _Store implements OnboardingCompletionStore {
  _Store(this.completed);
  bool completed;
  @override
  Future<bool> isCompleted() async => completed;
  @override
  Future<void> markCompleted() async => completed = true;
}

class _EmptyDiscovery extends DiscoveryController {
  @override
  Future<List<PublicProfile>> build() async => [];
}

Future<ProviderContainer> _start(
  WidgetTester tester, {
  AuthState auth = const AuthState.unauthenticated(),
  bool onboarding = true,
  bool profile = false,
}) async {
  await tester.pumpWidget(ProviderScope(overrides: [
    authControllerProvider.overrideWith(() => _Auth(auth)),
    onboardingCompletionStoreProvider.overrideWithValue(_Store(onboarding)),
    profileCompletionProvider.overrideWith((_) async => profile),
    discoveryControllerProvider.overrideWith(_EmptyDiscovery.new),
    incomingInterestSummaryProvider
        .overrideWith((_, __) async => const IncomingInterestSummary()),
  ], child: const NoxApp()));
  await tester.pump();
  await tester.pump();
  await tester.pump();
  await tester.pump();
  return ProviderScope.containerOf(tester.element(find.byType(NoxApp)));
}

void main() {
  testWidgets('completed onboarding leads from 1.5 second splash to welcome',
      (tester) async {
    final container = await _start(tester);
    expect(find.byType(SplashPage), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1499));
    expect(find.byType(WelcomePage), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(
        container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/welcome');
    expect(find.text('Hesap Oluştur'), findsOneWidget);
    expect(find.text('Giriş Yap'), findsOneWidget);
    expect(
        find.text('Gerçek bağlantılar daha derinde başlar.'), findsOneWidget);
    final logo = tester.widget<Image>(find.byType(Image));
    expect((logo.image as AssetImage).assetName,
        'assets/branding/nox_brand_overlay.png');
    expect(logo.fit, BoxFit.contain);
  });
  for (final entry in {
    'Hesap Oluştur': '/auth/register',
    'Giriş Yap': '/auth/login'
  }.entries) {
    testWidgets('${entry.key} opens ${entry.value}', (tester) async {
      final container = await _start(tester);
      container.read(appRouterProvider).go('/welcome');
      await tester.pumpAndSettle();
      await tester.tap(find.text(entry.key));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(
          container
              .read(appRouterProvider)
              .routeInformationProvider
              .value
              .uri
              .path,
          entry.value);
    });
  }
  testWidgets('new user completes required onboarding before welcome',
      (tester) async {
    final container = await _start(tester, onboarding: false);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(
        container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/onboarding');
    expect(find.byType(WelcomePage), findsNothing);
    await tester.tap(find.text('Atla'));
    await tester.pumpAndSettle();
    expect(
        await container.read(onboardingCompletionStoreProvider).isCompleted(),
        isTrue);
    expect(find.byType(WelcomePage), findsOneWidget);
  });
  testWidgets('direct welcome route cannot bypass onboarding', (tester) async {
    final container = await _start(tester, onboarding: false);
    container.read(appRouterProvider).go('/welcome');
    await tester.pumpAndSettle();
    expect(
        container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/onboarding');
    expect(find.byType(WelcomePage), findsNothing);
  });
  testWidgets('splash waits for auth resolution before showing welcome',
      (tester) async {
    final container = await _start(tester, auth: const AuthState.loading());
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.byType(SplashPage), findsOneWidget);
    expect(find.byType(WelcomePage), findsNothing);
    (container.read(authControllerProvider.notifier) as _Auth)
        .resolve(const AuthState.unauthenticated());
    await tester.pumpAndSettle();
    expect(find.byType(WelcomePage), findsOneWidget);
  });
  for (final entry in {
    'profile setup': const AuthState.authenticated(_user),
    'verification': const AuthState.verificationRequired(_user),
  }.entries) {
    testWidgets('signed-in ${entry.key} user skips welcome', (tester) async {
      final container = await _start(tester, auth: entry.value);
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.byType(WelcomePage), findsNothing);
      expect(
          container
              .read(appRouterProvider)
              .routeInformationProvider
              .value
              .uri
              .path,
          entry.key == 'verification'
              ? '/auth/verify-email'
              : '/profile/setup');
    });
  }
  testWidgets('completed authenticated profile redirects welcome to home',
      (tester) async {
    final container = await _start(tester,
        auth: const AuthState.authenticated(_user), profile: true);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(
        container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/home');
    expect(find.byType(WelcomePage), findsNothing);
    container.read(appRouterProvider).go('/welcome');
    await tester.pumpAndSettle();
    expect(
        container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/home');
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('welcome fits a small screen with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
        routes: [GoRoute(path: '/', builder: (_, __) => const WelcomePage())]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Hesap Oluştur'), findsOneWidget);
    expect(find.text('Giriş Yap'), findsOneWidget);
  });
}
