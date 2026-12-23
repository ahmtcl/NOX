import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/domain/anonymous_alias.dart';
import 'package:nox/app.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/presentation/interest_categories_page.dart';
import 'package:nox/features/discovery/presentation/incoming_interests_page.dart';
import 'package:nox/features/interest/application/incoming_interests_controller.dart';
import 'package:nox/features/interest/application/interest_controller.dart';
import 'package:nox/features/interest/domain/interest_repository.dart';
import 'package:nox/features/interest/domain/interaction.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/onboarding/application/onboarding_providers.dart';
import 'package:nox/features/onboarding/data/onboarding_completion_store.dart';

class _Auth extends AuthController {
  _Auth(this.signedIn);
  final bool signedIn;
  @override
  AuthState build() => signedIn
      ? const AuthState.authenticated(
          AuthUser(id: 'a', email: 'a@example.com', emailVerified: true))
      : const AuthState.unauthenticated();
}

class _Store implements OnboardingCompletionStore {
  @override
  Future<bool> isCompleted() async => true;
  @override
  Future<void> markCompleted() async {}
}

class _Incoming extends IncomingInterestsController {
  @override
  Future<IncomingInterestsState> build() async =>
      const IncomingInterestsState(items: [
        IncomingInterest(
            interaction: Interaction(
                fromUid: 'b', toUid: 'a', type: InteractionType.like),
            profile: PublicProfile(
                uid: 'b',
                displayName: 'Ada',
                photoUrls: ['https://example.com/hidden.jpg'])),
      ]);
}

Future<ProviderContainer> _start(WidgetTester tester,
    {bool signedIn = true}) async {
  await tester.pumpWidget(ProviderScope(overrides: [
    authControllerProvider.overrideWith(() => _Auth(signedIn)),
    profileCompletionProvider.overrideWith((_) async => true),
    onboardingCompletionStoreProvider.overrideWithValue(_Store()),
    incomingInterestsControllerProvider.overrideWith(_Incoming.new),
    premiumStateProvider.overrideWithValue(true),
    incomingInterestSummaryProvider
        .overrideWith((_, __) async => const IncomingInterestSummary()),
  ], child: const NoxApp()));
  await tester.pump();
  final container =
      ProviderScope.containerOf(tester.element(find.byType(NoxApp)));
  container.read(appRouterProvider).go('/discovery/categories');
  // Login keeps its existing animation, so use fixed route transition pumps.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
  return container;
}

void main() {
  testWidgets(
      'categories route picks a filter and stays distinct from incoming interests',
      (tester) async {
    final container = await _start(tester);
    await tester.pumpAndSettle();
    expect(find.byType(InterestCategoriesPage), findsOneWidget);
    expect(find.byType(IncomingInterestsPage), findsNothing);
    for (final label in InterestCategoriesPage.categories) {
      await tester.scrollUntilVisible(find.text(label), 120,
          scrollable: find.byType(Scrollable).first);
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byType(Image), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    await tester.ensureVisible(find.text('Kitap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kitap'));
    await tester.pumpAndSettle();
    expect(container.read(discoveryInterestProvider), 'Kitap');
    container.read(appRouterProvider).go('/discovery/interests');
    await tester.pumpAndSettle();
    expect(find.byType(IncomingInterestsPage), findsOneWidget);
    expect(find.byType(InterestCategoriesPage), findsNothing);
    expect(find.text('Ada'), findsNothing);
    expect(find.text(anonymousAlias('b')), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing);
  });
  testWidgets('category route preserves unauthenticated guard', (tester) async {
    final container = await _start(tester, signedIn: false);
    expect(
        container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/auth/login');
    expect(find.byType(InterestCategoriesPage), findsNothing);
  });
  testWidgets('category placeholders fit small screen with double text scale',
      (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: const InterestCategoriesPage(),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Yemek'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
