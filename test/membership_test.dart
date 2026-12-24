import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/presentation/discovery_page.dart';
import 'package:nox/features/interest/application/interest_controller.dart';
import 'package:nox/features/interest/data/firestore_interest_repository.dart';
import 'package:nox/features/interest/domain/interaction.dart';
import 'package:nox/features/interest/domain/interest_repository.dart';
import 'package:nox/features/premium/application/membership_controller.dart';
import 'package:nox/features/premium/data/membership_api.dart';
import 'package:nox/features/premium/domain/membership.dart';
import 'package:nox/features/premium/presentation/swipe_limit_page.dart';

class FakeMembershipApi implements MembershipApi {
  FakeMembershipApi(this.answer);
  Future<Membership> Function() answer;
  @override
  Future<Membership> load() => answer();
}

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'me', email: 'me@test.invalid', emailVerified: true));
}

class _People extends DiscoveryController {
  @override
  Future<List<PublicProfile>> build() async => const [
        PublicProfile(uid: 'p1', displayName: 'Ada', age: 26),
        PublicProfile(uid: 'p2', displayName: 'Mira', age: 31),
        PublicProfile(uid: 'p3', displayName: 'Ece', age: 33),
      ];
}

class _Interests implements AtomicInterestRepository {
  final sent = <Interaction>[];
  InterestFailure? failure;
  @override
  Future<Never?> submitWithMatch(Interaction interaction) async {
    if (failure != null) throw failure!;
    sent.add(interaction);
    return null;
  }

  @override
  Future<IncomingInterestSummary> incomingSummary(String uid) async =>
      const IncomingInterestSummary();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Interests interests;
  late ProviderContainer c;
  late FakeMembershipApi server;
  Future<void> open(WidgetTester t, Membership membership,
      {Size size = const Size(390, 844), double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    interests = _Interests();
    server = FakeMembershipApi(() async => membership);
    await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          discoveryControllerProvider.overrideWith(_People.new),
          interestRepositoryProvider.overrideWithValue(interests),
          membershipApiProvider.overrideWithValue(server),
        ],
        child: MaterialApp(
            theme: NoxTheme.dark,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: const DiscoveryPage())));
    await t.pumpAndSettle();
    c = ProviderScope.containerOf(t.element(find.byType(DiscoveryPage)));
  }

  Finder title(String text) => find.text(text).hitTestable();
  Membership waiting(Duration time) => Membership(
      swipeLimit: 20, swipesLeft: 0, refreshAt: DateTime.now().add(time));

  testWidgets('the last free swipe is sent, the next one shows the wait',
      (t) async {
    await open(t, const Membership(swipeLimit: 20, swipesLeft: 1));
    expect(find.text('1'), findsOneWidget);
    await t.drag(title('Ada, 26'), const Offset(320, 0));
    await t.pumpAndSettle();
    expect(interests.sent, hasLength(1));
    expect(find.byType(SwipeLimitPage), findsNothing);
    expect(find.text('0'), findsOneWidget);

    await t.drag(title('Mira, 31'), const Offset(-320, 0));
    await t.pumpAndSettle();
    expect(interests.sent, hasLength(1), reason: 'nothing leaves the phone');
    expect(find.byType(SwipeLimitPage), findsOneWidget);
    expect(find.text('Kaydırma hakkın doldu'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^(11:59:|12:00:00)')), findsOneWidget);
    expect(find.text('Basic'), findsOneWidget);
    expect(find.text('Deluxe'), findsOneWidget);
    expect(find.text('Basic ve Deluxe’te kaydırma sınırı ve bekleme yok.'),
        findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    expect(title('Mira, 31'), findsOneWidget, reason: 'the card came back');
  });

  testWidgets('a refusal from the server shows the server\'s remaining time',
      (t) async {
    await open(t, const Membership(swipeLimit: 20, swipesLeft: 9));
    interests.failure = const InterestFailure('swipeLimit',
        wait: Duration(hours: 3, minutes: 20));
    await t.tap(find.text('Geç'));
    await t.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^03:(19|20):')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the wait ends on the open page and swiping works again',
      (t) async {
    await open(t, waiting(const Duration(milliseconds: 300)));
    await t.tap(find.text('Geç'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(SwipeLimitPage), findsOneWidget);
    server.answer =
        () async => const Membership(swipeLimit: 20, swipesLeft: 20);
    // The countdown follows the real clock, not the test's.
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(find.text('Hakların yenilendi'), findsOneWidget);
    await t.tap(find.text('Keşfetmeye Devam Et'));
    await t.pumpAndSettle();
    expect(find.text('20'), findsOneWidget);
    await t.tap(find.text('Geç'));
    await t.pumpAndSettle();
    expect(interests.sent, hasLength(1));
    expect(find.text('19'), findsOneWidget);
  });

  testWidgets('the wait fits a small phone with large text', (t) async {
    await open(t, waiting(const Duration(hours: 12)),
        size: const Size(320, 568), scale: 2);
    SwipeLimitPage.open(t.element(find.byType(DiscoveryPage)));
    await t.pumpAndSettle();
    expect(find.byType(SwipeLimitPage), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a paid plan has no count and undoes the last pass', (t) async {
    await open(t, const Membership(plan: MembershipPlan.basic));
    expect(find.byIcon(Icons.swipe_rounded), findsNothing);
    expect(find.byTooltip('Son geçişi geri al'), findsNothing);
    await t.tap(find.text('Geç'));
    await t.pumpAndSettle();
    expect(title('Ada, 26'), findsNothing);
    await t.tap(find.byTooltip('Son geçişi geri al'));
    await t.pumpAndSettle();
    expect(title('Ada, 26'), findsOneWidget);
    expect(find.byTooltip('Son geçişi geri al'), findsNothing);
    await t.tap(find.text('İlgimi Çekti'));
    await t.pumpAndSettle();
    expect(interests.sent.map((i) => (i.toUid, i.type)),
        [('p1', InteractionType.pass), ('p1', InteractionType.like)]);
  });

  testWidgets('undo is offered to a free member but not given', (t) async {
    await open(t, const Membership(swipeLimit: 20, swipesLeft: 9));
    await t.tap(find.text('Geç'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Son geçişi geri al'));
    await t.pumpAndSettle();
    expect(find.text('Geri alma, Basic ve Deluxe planlarında var.'),
        findsOneWidget);
    expect(c.read(discoveryControllerProvider).requireValue.first.uid, 'p2');
  });

  testWidgets('a used up Special Interest says so before the reasons',
      (t) async {
    await open(
        t, const Membership(plan: MembershipPlan.basic, specialLimit: 1));
    await t.tap(find.byTooltip('Özel İlgi'));
    await t.pumpAndSettle();
    expect(find.textContaining('Bugünkü 1 Özel İlgi hakkını kullandın.'),
        findsOneWidget);
    expect(find.text('Neden özellikle ilgini çekti?'), findsNothing);
  });

  test('server numbers are read, the wait from this phone\'s clock', () {
    final now = DateTime(2026, 1, 1, 12);
    final m = Membership.fromServer({
      'plan': 'free',
      'swipeLimit': 20,
      'swipesLeft': 0,
      'refreshInMs': 3600000,
      'specialLimit': 0,
      'specialLeft': 0
    }, now: now);
    expect(m.refreshAt, DateTime(2026, 1, 1, 13));
    expect((m.locked(now), m.left(now)), (true, 0));
    final later = DateTime(2026, 1, 1, 13, 0, 1);
    expect((m.locked(later), m.left(later)), (false, 20));
  });

  for (final (details, code) in [
    ({'reason': 'swipeLimit', 'refreshInMs': 60000}, 'swipeLimit'),
    ({'reason': 'premiumRequired'}, 'premiumRequired'),
    ({'reason': 'specialLimit'}, 'specialLimit'),
  ]) {
    test('the server\'s $code refusal keeps its meaning', () async {
      final repository = FirestoreInterestRepository(
          firestore: _NoFirestore(),
          invoke: (_) async => throw FirebaseFunctionsException(
              code: 'resource-exhausted', message: 'x', details: details));
      await expectLater(
          repository.submit(const Interaction(
              fromUid: 'a', toUid: 'b', type: InteractionType.like)),
          throwsA(isA<InterestFailure>()
              .having((e) => e.code, 'code', code)
              .having((e) => e.wait?.inSeconds, 'wait',
                  code == 'swipeLimit' ? 60 : null)));
    });
  }
}

class _NoFirestore extends Fake implements FirebaseFirestore {}
