import 'dart:math' as math;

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
import 'package:nox/features/discovery/application/discovery_filter_controller.dart';
import 'package:nox/features/discovery/domain/discovery_filter.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/presentation/discovery_page.dart';
import 'package:nox/features/interest/application/incoming_interests_controller.dart';
import 'package:nox/features/interest/application/interest_controller.dart';
import 'package:nox/features/interest/data/callable_interest_repository.dart';
import 'package:nox/features/interest/domain/interaction.dart';
import 'package:nox/features/interest/domain/interest_repository.dart';
import 'package:nox/features/premium/application/membership_controller.dart';
import 'package:nox/features/premium/data/membership_api.dart';
import 'package:nox/features/premium/domain/membership.dart';
import 'package:nox/features/premium/presentation/packs.dart';
import 'package:nox/features/premium/presentation/swipe_limit_page.dart';

class FakeMembershipApi implements MembershipApi {
  FakeMembershipApi(this.answer, {this.onBoost});
  Future<Membership> Function()? onBoost;
  Future<Membership> Function() answer;
  @override
  Future<Membership> load() => answer();
  @override
  Future<Membership> boost() => onBoost!();
}

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'me', email: 'me@test.invalid', emailVerified: true));
}

const _everyone = [
  PublicProfile(uid: 'p1', displayName: 'Ada', age: 26),
  PublicProfile(uid: 'p2', displayName: 'Mira', age: 31),
  PublicProfile(uid: 'p3', displayName: 'Ece', age: 33),
];

class _People extends DiscoveryController {
  _People(this.people);
  final List<PublicProfile> people;
  @override
  Future<List<PublicProfile>> build() async => people;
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
      {Size size = const Size(390, 844),
      double scale = 1,
      List<PublicProfile> people = _everyone}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    interests = _Interests();
    server = FakeMembershipApi(() async => membership);
    await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          discoveryControllerProvider.overrideWith(() => _People(people)),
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

  testWidgets('a bought pack goes on after the last free swipe', (t) async {
    await open(
        t,
        Membership(
            swipeLimit: 20,
            swipesLeft: 0,
            extraSwipes: 1,
            refreshAt: DateTime.now().add(const Duration(hours: 5))));
    expect(find.text('1'), findsOneWidget);
    await t.tap(find.text('Geç'));
    await t.pumpAndSettle();
    expect(interests.sent, hasLength(1));
    await t.tap(find.text('Geç'));
    await t.pumpAndSettle();
    expect(interests.sent, hasLength(1));
    expect(find.byType(SwipeLimitPage), findsOneWidget);
    await t.scrollUntilVisible(find.text('5 Kaydırma'), 200,
        scrollable: find
            .descendant(
                of: find.byType(SwipeLimitPage),
                matching: find.byType(Scrollable))
            .first);
    expect(find.text('₺99,99'), findsOneWidget);
  });

  testWidgets('a free member with a pack may send Special Interest', (t) async {
    await open(
        t, const Membership(swipeLimit: 20, swipesLeft: 9, extraSpecials: 1));
    await t.tap(find.byTooltip('Özel İlgi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mizahı'));
    await t.pump();
    await t.tap(find.text('Özel İlgi Gönder'));
    await t.pumpAndSettle();
    expect(interests.sent.single.type, InteractionType.specialInterest);
    expect(c.read(membershipProvider).requireValue.extraSpecials, 0);
    expect(c.read(membershipProvider).requireValue.left(), 9);
  });

  testWidgets('boosted people carry a tag and the filter button its count',
      (t) async {
    await open(t, const Membership(),
        people: const [PublicProfile(uid: 'x', boosted: true)]);
    expect(find.text('Öne çıkan'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Öne çıkan')), findsOneWidget);
    c
        .read(discoveryFilterProvider.notifier)
        .apply(const DiscoveryFilter(distanceKm: 0, withPhoto: true));
    await t.pumpAndSettle();
    // Only distance belongs to the free plan.
    expect(find.byTooltip('Filtreler, 1 açık'), findsOneWidget);
  });

  testWidgets('a boost starts once and shows the time left', (t) async {
    await open(t, const Membership(boosts: 1));
    showBoostSheet(t.element(find.byType(DiscoveryPage)));
    await t.pumpAndSettle();
    server.onBoost = () async => throw const BoostFailure('hidden');
    await t.tap(find.textContaining('Şimdi Başlat'));
    await t.pumpAndSettle();
    expect(find.textContaining('görünmüyorsun'), findsOneWidget);
    server.onBoost = () async =>
        Membership(boostUntil: DateTime.now().add(const Duration(minutes: 60)));
    await t.tap(find.textContaining('Şimdi Başlat'));
    await t.pumpAndSettle();
    expect(find.text('Öne çıkıyorsun'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^(59:|1:00:00)')), findsOneWidget);
    expect(find.textContaining('Şimdi Başlat'), findsNothing);
  });

  testWidgets('the NOX name jumps while boosted, then rests again', (t) async {
    await open(
        t,
        Membership(
            boostUntil: DateTime.now().add(const Duration(minutes: 10))));
    expect(find.text('NOX'), findsNothing);
    final letter = find.text('O');
    final rest = t.getCenter(letter).dy;
    var top = rest;
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
      top = math.min(top, t.getCenter(letter).dy);
    }
    expect(top, lessThan(rest - 3));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('NOX, şu an öne çıkıyorsun'));
    await t.pumpAndSettle();
    expect(find.text('Öne çıkıyorsun'), findsOneWidget);
    await t.tap(find.text('Tamam'));
    await t.pumpAndSettle();
    await t.pump(const Duration(minutes: 10));
    // The test's clock moved, the phone's did not; the mark asks the phone's.
    c.read(membershipProvider.notifier).state = const AsyncData(Membership());
    await t.pumpAndSettle();
    expect(find.text('NOX'), findsOneWidget);
  });

  testWidgets('without a boost the sheet sells one, and sales are closed',
      (t) async {
    await open(t, const Membership());
    showBoostSheet(t.element(find.byType(DiscoveryPage)));
    await t.pumpAndSettle();
    expect(find.text('1 Boost Al · ₺59,99'), findsOneWidget);
    await t.tap(find.textContaining('5 Boost'));
    await t.pump();
    expect(find.text('5 Boost Al · ₺239,99'), findsOneWidget);
    await t.tap(find.textContaining('3 Boost'));
    await t.pump();
    await t.tap(find.text('3 Boost Al · ₺159,99'));
    await t.pumpAndSettle();
    expect(find.text('Satış henüz açılmadı'), findsOneWidget);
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
      final repository = CallableInterestRepository(
          invoke: (_, __) async => throw FirebaseFunctionsException(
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

  test('who is interested comes from the server, page by page', () async {
    final asked = <(String, Map<String, Object?>)>[];
    final repository = CallableInterestRepository(invoke: (name, data) async {
      asked.add((name, data));
      return name == 'getIncomingSummary'
          ? {'likes': 2, 'specialInterests': 1}
          : {
              'items': [
                {'fromUid': 'b', 'type': 'specialInterest', 'reason': 'humor'},
                {'fromUid': 'c', 'type': 'like'}
              ],
              'nextCursor': '1.2.c_me'
            };
    });
    final summary = await repository.incomingSummary('me');
    expect((summary.likes, summary.specialInterests), (2, 1));
    final page = await repository.getIncomingInteractions('me');
    expect(page.items.map((i) => (i.fromUid, i.toUid, i.type, i.reason)), [
      ('b', 'me', InteractionType.specialInterest, SpecialInterestReason.humor),
      ('c', 'me', InteractionType.like, null)
    ]);
    await repository.getIncomingInteractions('me', cursor: page.cursor);
    expect(asked.last.$2, {'limit': 10, 'cursor': '1.2.c_me'});
  });

  test('a plan that ended closes the list of interested people', () async {
    var plan = MembershipPlan.deluxe;
    final c = ProviderContainer(overrides: [
      authControllerProvider.overrideWith(_Auth.new),
      membershipApiProvider.overrideWithValue(
          FakeMembershipApi(() async => Membership(plan: plan))),
      interestRepositoryProvider.overrideWithValue(CallableInterestRepository(
          invoke: (_, __) async => throw FirebaseFunctionsException(
              code: 'permission-denied',
              message: 'x',
              details: {'reason': 'premiumRequired'}))),
    ]);
    addTearDown(c.dispose);
    await c.read(membershipProvider.future);
    expect(c.read(incomingAccessProvider), isTrue);
    plan = MembershipPlan.free;
    c.listen(incomingInterestsControllerProvider, (_, __) {});
    await expectLater(c.read(incomingInterestsControllerProvider.future),
        throwsA(isA<InterestFailure>()));
    expect(c.read(incomingAccessProvider), isFalse);
  });
}

class NoFirestore extends Fake implements FirebaseFirestore {}
