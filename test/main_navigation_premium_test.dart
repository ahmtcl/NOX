import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/core/routing/main_navigation_shell.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/application/discovery_room_controller.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/interest/application/interest_controller.dart'
    show incomingInterestSummaryProvider;
import 'package:nox/features/interest/application/incoming_interests_controller.dart';
import 'package:nox/features/interest/domain/interest_repository.dart';
import 'package:nox/features/match/application/match_controller.dart';
import 'package:nox/features/match/domain/match.dart';
import 'package:nox/features/match/domain/match_repository.dart';
import 'package:nox/features/onboarding/application/onboarding_providers.dart';
import 'package:nox/features/onboarding/data/onboarding_completion_store.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/profile/application/profile_setup_controller.dart';
import 'package:nox/features/profile/presentation/personal_profile_page.dart';
import 'package:nox/features/discovery/presentation/discovery_page.dart';
import 'package:nox/features/discovery/presentation/discovery_room_page.dart';
import 'package:nox/features/discovery/presentation/incoming_interests_page.dart';
import 'package:nox/features/discovery/presentation/interest_categories_page.dart';
import 'package:nox/features/match/presentation/match_page.dart';
import 'package:nox/features/premium/application/membership_controller.dart';
import 'package:nox/features/premium/domain/membership.dart';
import 'package:nox/features/premium/presentation/premium_page.dart';
import 'membership_test.dart' show FakeMembershipApi;
import 'personal_profile_test.dart' as profile;
import 'hidden_chat_flow_test.dart' as hidden;
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/discovery/application/profile_reveal_controller.dart';
import 'package:nox/features/discovery/application/three_questions_controller.dart';

class Auth extends AuthController {
  Auth(this.initial);
  final AuthState initial;
  @override
  AuthState build() => initial;
  void change(AuthState next) => state = next;
}

class Store implements OnboardingCompletionStore {
  Store(this.completed);
  bool completed;
  Completer<bool>? pending;
  @override
  Future<bool> isCompleted() async =>
      pending != null ? pending!.future : completed;
  @override
  Future<void> markCompleted() async => completed = true;
}

class Discovery extends DiscoveryController {
  @override
  Future<List<PublicProfile>> build() async => [];
}

class OneProfile extends DiscoveryController {
  @override
  Future<List<PublicProfile>> build() async => const [PublicProfile(uid: 'b')];
}

class Incoming extends IncomingInterestsController {
  @override
  Future<IncomingInterestsState> build() async =>
      const IncomingInterestsState();
}

class Matches implements MatchRepository {
  @override
  Future<List<NoxMatch>> getMatches(String uid) async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected match mutation');
}

const authenticated = AuthState.authenticated(profile.user);
const nav = ValueKey('main-bottom-navigation');
Future<ProviderContainer> open(WidgetTester t,
    {String path = '/home',
    AuthState auth = authenticated,
    bool onboarding = true,
    bool completedProfile = true,
    bool premium = false,
    Future<Membership> Function()? membership,
    Store? store,
    bool small = false,
    bool candidate = false}) async {
  SharedPreferences.setMockInitialValues({'onboarding_completed': onboarding});
  if (small) {
    t.view.physicalSize = const Size(320, 480);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }
  final c = ProviderContainer(overrides: [
    authControllerProvider.overrideWith(() => Auth(auth)),
    onboardingCompletionStoreProvider
        .overrideWithValue(store ?? Store(onboarding)),
    profileCompletionProvider.overrideWith((_) async => completedProfile),
    discoveryControllerProvider
        .overrideWith(candidate ? OneProfile.new : Discovery.new),
    discoveryRoomProvider.overrideWith((_, __) async => []),
    incomingInterestsControllerProvider.overrideWith(Incoming.new),
    incomingInterestSummaryProvider
        .overrideWith((_, __) async => const IncomingInterestSummary(likes: 1)),
    matchRepositoryProvider.overrideWithValue(Matches()),
    profileRepositoryProvider.overrideWithValue(profile.Repository()),
    membershipApiProvider.overrideWithValue(FakeMembershipApi(membership ??
        () async => premium
            ? const Membership(plan: MembershipPlan.deluxe)
            : const Membership(swipeLimit: 20, swipesLeft: 20))),
    profileRevealApiProvider.overrideWith(
        (_) => throw StateError('Premium must not access reveal APIs')),
    discoverySessionRepositoryProvider.overrideWith(
        (_) => throw StateError('Premium must not change sessions')),
  ]);
  addTearDown(c.dispose);
  final router = c.read(appRouterProvider);
  router.go(path);
  await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
          theme: NoxTheme.dark,
          routerConfig: router,
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(small ? 2 : 1)),
              child: child!))));
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  return c;
}

String path(ProviderContainer c) => c
    .read(appRouterProvider)
    .routerDelegate
    .currentConfiguration
    .last
    .matchedLocation;
Future<void> tab(WidgetTester t, String label) async {
  final finder =
      find.descendant(of: find.byKey(nav), matching: find.text(label));
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  for (final small in [false, true]) {
    testWidgets(
        'incoming gate preserves Premium access and route at scale $small',
        (t) async {
      final c = await open(t, path: '/discovery/interests', small: small);
      await t.pumpAndSettle();
      expect(find.byType(ListTile), findsNothing);
      final button = find.widgetWithText(FilledButton, "Premium'u Keşfet");
      await t.ensureVisible(button);
      final context = t.element(button);
      expect(
          Theme.of(context)
              .filledButtonTheme
              .style!
              .backgroundColor!
              .resolve({}),
          NoxPalette.text);
      expect(c.read(premiumStateProvider), false);
      expect(t.takeException(), isNull);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(path(c), '/premium');
      expect(c.read(premiumStateProvider), false);
    });
  }
  testWidgets('Discovery room tab is highlighted and back returns Discovery',
      (t) async {
    final c = await open(t);
    await t.pumpAndSettle();
    await t.tap(find.descendant(
        of: find.byKey(nav), matching: find.text('Keşif Odası')));
    await t.pumpAndSettle();
    expect(path(c), '/discovery/room');
    expect(find.byType(DiscoveryRoomPage), findsOneWidget);
    final room = t
        .widgetList<Semantics>(find.descendant(
            of: find.byKey(nav), matching: find.byType(Semantics)))
        .singleWhere((w) => w.properties.label == 'Keşif Odası');
    expect(room.properties.selected, isTrue);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(path(c), '/home');
  });
  testWidgets(
      'existing Special Interest gate opens Premium without granting access',
      (t) async {
    final c = await open(t, candidate: true);
    await t.pumpAndSettle();
    await Scrollable.ensureVisible(t.element(find.byTooltip('Özel İlgi')),
        alignment: .5);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Özel İlgi'));
    await t.pumpAndSettle();
    await t.tap(find.text("Premium'u Keşfet"));
    await t.pumpAndSettle();
    expect(path(c), '/premium');
    expect(find.byKey(nav), findsOneWidget);
    expect(c.read(premiumStateProvider), isFalse);
  });
  testWidgets(
      'profile menu also leads to the Premium tab, back returns to Discovery',
      (t) async {
    final c = await open(t, path: '/profile');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
        find.descendant(
            of: find.byType(PersonalProfilePage),
            matching: find.text('Premium')),
        200,
        scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.descendant(
        of: find.byType(PersonalProfilePage), matching: find.text('Premium')));
    await t.pumpAndSettle();
    await t.tap(find.descendant(
        of: find.byType(PersonalProfilePage), matching: find.text('Premium')));
    await t.pumpAndSettle();
    expect(path(c), '/premium');
    expect(find.byKey(nav), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(path(c), '/home');
  });
  for (final flow in ['questions', 'hidden-chat', 'reveal']) {
    testWidgets(
        '$flow deep link keeps session parameters and hides bottom navigation',
        (t) async {
      final f = hidden.Fixture();
      f.sessions.values['a_b'] = hidden.session(
          status: flow == 'questions'
              ? DiscoverySessionStatus.questions
              : DiscoverySessionStatus.hiddenChat);
      final c = await f.open(t,
          path: '/discovery/sessions/a_b/$flow?userA=a&userB=b');
      expect(path(c), '/discovery/sessions/a_b/$flow');
      expect(find.byKey(nav), findsNothing);
      expect(
          c
              .read(appRouterProvider)
              .routerDelegate
              .currentConfiguration
              .uri
              .queryParameters,
          {'userA': 'a', 'userB': 'b'});
    });
  }
  for (final route in ['/', '/welcome', '/auth/login', '/auth/register']) {
    testWidgets('$route never contains bottom navigation', (t) async {
      await open(t, path: route, auth: const AuthState.unauthenticated());
      expect(find.byKey(nav), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets('profile setup stays outside shell', (t) async {
    final c = await open(t, path: '/profile/setup', completedProfile: false);
    await t.pumpAndSettle();
    expect(path(c), '/profile/setup');
    expect(find.byKey(nav), findsNothing);
  });
  testWidgets(
      'five tabs open preserved routes and selected semantics track navigation',
      (t) async {
    final c = await open(t);
    await t.pumpAndSettle();
    final semantics = t.ensureSemantics();
    final labels = ['Keşfet', 'Keşif Odası', 'Eşleşmeler', 'Premium', 'Profil'];
    final types = [
      DiscoveryPage,
      DiscoveryRoomPage,
      MatchPage,
      PremiumPage,
      PersonalProfilePage
    ];
    for (var i = 0; i < 5; i++) {
      await tab(t, labels[i]);
      expect(path(c), mainTabPaths[i]);
      expect(find.byType(types[i]), findsOneWidget);
      final nodes = t
          .widgetList<Semantics>(find.descendant(
              of: find.byKey(nav), matching: find.byType(Semantics)))
          .where((w) => labels.contains(w.properties.label))
          .toList();
      expect(nodes, hasLength(5));
      for (var j = 0; j < 5; j++) {
        expect(nodes[j].properties.selected, j == i);
      }
    }
    semantics.dispose();
  });
  testWidgets(
      'Android back from secondary tab returns home and home permits exit',
      (t) async {
    final c = await open(t, path: '/profile');
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(path(c), '/home');
    expect(
        t.widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope)).canPop,
        isTrue);
  });
  testWidgets(
      'pushed profile editor hides shell and back restores selected profile',
      (t) async {
    final c = await open(t, path: '/profile');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Profilini Düzenle'), 200,
        scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Profilini Düzenle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Profilini Düzenle'));
    await t.pumpAndSettle();
    expect(path(c), '/profile/edit');
    expect(find.byKey(nav), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(path(c), '/profile');
    expect(find.byKey(nav), findsOneWidget);
  });
  for (final route in mainTabPaths) {
    testWidgets('deep link $route opens its selected main section', (t) async {
      final c = await open(t, path: route);
      await t.pumpAndSettle();
      expect(path(c), route);
      expect(find.byKey(nav), findsOneWidget);
    });
  }
  testWidgets('logout hides shell and prevents reentry including Premium',
      (t) async {
    final c = await open(t, path: '/profile');
    await t.pumpAndSettle();
    (c.read(authControllerProvider.notifier) as Auth)
        .change(const AuthState.unauthenticated());
    await t.pumpAndSettle();
    expect(path(c), '/auth/login');
    expect(find.byKey(nav), findsNothing);
    for (final route in mainTabPaths) {
      c.read(appRouterProvider).go(route);
      await t.pumpAndSettle();
      expect(path(c), '/auth/login');
    }
  });
  testWidgets('onboarding and profile completion are required before shell',
      (t) async {
    final c = await open(t, onboarding: false);
    await t.pumpAndSettle();
    expect(path(c), '/onboarding');
    expect(find.byKey(nav), findsNothing);
    await t.pumpWidget(const SizedBox());
    final p = await open(t, completedProfile: false);
    await t.pumpAndSettle();
    expect(path(p), '/profile/setup');
    expect(find.byKey(nav), findsNothing);
  });
  testWidgets('verification and auth loading keep shell content hidden',
      (t) async {
    final c =
        await open(t, auth: const AuthState.verificationRequired(profile.user));
    await t.pump(const Duration(milliseconds: 400));
    expect(path(c), '/auth/verify-email');
    expect(find.byKey(nav), findsNothing);
    await t.pumpWidget(const SizedBox());
    await open(t, auth: const AuthState.loading());
    expect(find.byKey(nav), findsNothing);
    expect(find.byType(DiscoveryPage), findsNothing);
  });
  testWidgets('logout during async onboarding guard cannot expose shell',
      (t) async {
    final store = Store(true)..pending = Completer<bool>();
    final c = await open(t, store: store);
    (c.read(authControllerProvider.notifier) as Auth)
        .change(const AuthState.unauthenticated());
    store.pending!.complete(true);
    await t.pumpAndSettle();
    expect(path(c), '/auth/login');
    expect(find.byKey(nav), findsNothing);
  });
  testWidgets(
      'interest categories and incoming interests remain separate outside shell',
      (t) async {
    final c = await open(t);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('İlgi Alanları'));
    await t.pumpAndSettle();
    expect(find.byType(InterestCategoriesPage), findsOneWidget);
    expect(find.byKey(nav), findsNothing);
    c.read(appRouterProvider).go('/discovery/interests');
    await t.pumpAndSettle();
    expect(find.byType(IncomingInterestsPage), findsOneWidget);
    expect(find.byType(InterestCategoriesPage), findsNothing);
    await t.tap(find.text("Premium'u Keşfet"));
    await t.pumpAndSettle();
    expect(path(c), '/premium');
  });
  for (final route in [
    '/profile/edit',
    '/settings',
    '/settings/privacy',
    '/onboarding'
  ]) {
    testWidgets('$route has no bottom navigation', (t) async {
      await open(t, path: route);
      await t.pumpAndSettle();
      expect(find.byKey(nav), findsNothing);
    });
  }
  for (final plan in MembershipPlan.values) {
    testWidgets('Premium page states plan ${plan.name} and what each costs',
        (t) async {
      final c = await open(t,
          path: '/premium',
          membership: () async => plan == MembershipPlan.free
              ? const Membership(swipeLimit: 20, swipesLeft: 7)
              : Membership(plan: plan, specialLimit: 5, specialLeft: 3));
      await t.pumpAndSettle();
      final name = switch (plan) {
        MembershipPlan.free => 'Ücretsiz',
        MembershipPlan.basic => 'Basic',
        MembershipPlan.deluxe => 'Deluxe'
      };
      expect(find.text('Planın: $name'), findsOneWidget);
      expect(
          find.text(plan == MembershipPlan.free
              ? '7 kaydırma hakkın kaldı.'
              : 'Kaydırman sınırsız. Bugün 3 Özel İlgi hakkın var.'),
          findsOneWidget);
      expect(
          find.textContaining('₺149,99', findRichText: true), findsOneWidget);
      expect(
          find.textContaining('₺299,99', findRichText: true), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(c.read(premiumStateProvider), plan != MembershipPlan.free);
      expect(c.read(incomingAccessProvider), plan == MembershipPlan.deluxe);
      // The plan already owned cannot be bought again.
      final button = find.byType(FilledButton);
      expect(t.widget<FilledButton>(button).onPressed == null,
          plan == MembershipPlan.deluxe);
    });
  }
  testWidgets('choosing a plan says the sale is not open and grants nothing',
      (t) async {
    final c = await open(t, path: '/premium');
    await t.pumpAndSettle();
    final basic = find.text('Beklemeden keşfet.');
    await t.ensureVisible(basic);
    await t.tap(basic);
    await t.pumpAndSettle();
    final button = find.text('Basic ile Devam Et');
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.text('Satış henüz açılmadı'), findsOneWidget);
    expect(find.textContaining('hiçbir ücret alınmadı'), findsOneWidget);
    expect(c.read(premiumStateProvider), false);
  });
  testWidgets('Premium loading, error and retry are handled', (t) async {
    final pending = Completer<Membership>();
    var calls = 0;
    await open(t, path: '/premium', membership: () {
      calls++;
      return calls == 1 ? pending.future : Future.value(const Membership());
    });
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.completeError(StateError('Failure'));
    await t.pumpAndSettle();
    expect(find.text('Planın şu an gösterilemiyor.'), findsOneWidget);
    await t.tap(find.text('Tekrar dene'));
    await t.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Planın: Ücretsiz'), findsOneWidget);
  });
  for (final route in mainTabPaths) {
    testWidgets('$route fits small screen and double text scale', (t) async {
      await open(t, path: route, small: true);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await tab(t, 'Profil');
      expect(t.takeException(), isNull);
    });
  }
}
