import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/core/widgets/nox_avatar.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/application/discovery_room_controller.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/presentation/discovery_room_page.dart';
import 'package:nox/features/interest/application/interest_controller.dart';
import 'package:nox/features/interest/domain/interaction.dart';
import 'package:nox/features/interest/domain/interest_repository.dart';
import 'package:nox/features/discovery/domain/discovery_repository.dart';
import 'package:nox/features/match/domain/match.dart';
import 'package:nox/features/match/presentation/match_celebration.dart';
import 'package:nox/features/premium/application/membership_controller.dart';
import 'package:nox/features/premium/domain/membership.dart';

import 'membership_test.dart' show FakeMembershipApi;

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'me', email: 'me@test.invalid', emailVerified: true));
}

class _Deck extends DiscoveryController {
  @override
  Future<List<PublicProfile>> build() async => const [];
}

class _People implements DiscoveryRepository {
  @override
  Future<Map<String, PublicProfile>> getPublicProfilesByIds(
          Set<String> ids) async =>
      {
        for (final id in ids)
          id: PublicProfile(uid: id, displayName: id, age: 30)
      };
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Interests implements AtomicInterestRepository {
  _Interests(this.waiting);
  final Map<String, InteractionType> waiting;
  final sent = <Interaction>[];
  bool match = false;
  int lists = 0;

  @override
  Future<NoxMatch?> submitWithMatch(Interaction interaction) async {
    sent.add(interaction);
    waiting.remove(interaction.toUid);
    return match
        ? NoxMatch(userAUid: interaction.toUid, userBUid: interaction.fromUid)
        : null;
  }

  @override
  Future<IncomingInterestSummary> incomingSummary(String uid) async {
    int of(InteractionType type) =>
        waiting.values.where((value) => value == type).length;
    return IncomingInterestSummary(
        likes: of(InteractionType.like),
        specialInterests: of(InteractionType.specialInterest));
  }

  @override
  Future<IncomingInteractionPage> getIncomingInteractions(String uid,
      {Object? cursor, int pageSize = 10}) async {
    lists++;
    return IncomingInteractionPage(items: [
      for (final MapEntry(:key, :value) in waiting.entries)
        Interaction(fromUid: key, toUid: uid, type: value)
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Interests interests;
  Future<void> open(
      WidgetTester t, MembershipPlan plan, Map<String, InteractionType> waiting,
      {Size size = const Size(390, 844), double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    interests = _Interests(waiting);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const DiscoveryRoomPage()),
      GoRoute(
          path: '/discovery/interests', builder: (_, __) => const Text('tümü')),
      GoRoute(path: '/matches', builder: (_, __) => const Text('eşleşmeler')),
    ]);
    addTearDown(router.dispose);
    await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          discoveryControllerProvider.overrideWith(_Deck.new),
          discoveryRoomProvider.overrideWith((_, __) async => []),
          discoveryRepositoryProvider.overrideWithValue(_People()),
          interestRepositoryProvider.overrideWithValue(interests),
          membershipApiProvider.overrideWithValue(
              FakeMembershipApi(() async => Membership(plan: plan))),
        ],
        child: MaterialApp.router(
            theme: NoxTheme.dark,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            routerConfig: router)));
    await t.pumpAndSettle();
  }

  const like = InteractionType.like, special = InteractionType.specialInterest;

  testWidgets('without interest there is no row', (t) async {
    for (final plan in [MembershipPlan.free, MembershipPlan.deluxe]) {
      await open(t, plan, {});
      expect(find.text('Tümü'), findsNothing);
      expect(find.text('Kim onlar?'), findsNothing);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('other plans see dark windows, and nobody is asked for',
      (t) async {
    await open(t, MembershipPlan.basic,
        {for (var i = 0; i < 8; i++) 'Kişi$i': i == 0 ? special : like});
    expect(find.text('8 kişi sana bakıyor'), findsOneWidget);
    expect(interests.lists, 0);
    expect(find.byType(NoxAvatar), findsNothing);
    expect(find.textContaining('Kişi'), findsNothing);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    await t.drag(find.byType(ListView).last, const Offset(-600, 0));
    await t.pumpAndSettle();
    expect(find.text('+2'), findsOneWidget);
    await t.tap(find.text('Kim onlar?'));
    await t.pumpAndSettle();
    expect(find.text('tümü'), findsOneWidget);
  });

  testWidgets('Deluxe opens a window, likes back and celebrates the match',
      (t) async {
    await open(t, MembershipPlan.deluxe, {'Ada': like, 'Ece': special});
    expect(find.text('Penceresini sana açanlar'), findsOneWidget);
    expect(find.bySemanticsLabel('Ece. Özel İlgi'), findsOneWidget);
    interests.match = true;
    await t.tap(find.text('Ada'));
    await t.pumpAndSettle();
    expect(find.text('Seni beğendi'), findsOneWidget);
    await t.tap(find.text('Benim de İlgimi Çekti'));
    await t.pumpAndSettle();
    expect(interests.sent.single.toUid, 'Ada');
    expect(interests.sent.single.type, like);
    expect(find.byType(MatchCelebration), findsOneWidget);
  });

  testWidgets('passing closes that window for good', (t) async {
    await open(t, MembershipPlan.deluxe, {'Ada': like, 'Ece': special});
    await t.tap(find.text('Ada'));
    await t.pumpAndSettle();
    await t.tap(find.text('Geç'));
    await t.pumpAndSettle();
    expect(interests.sent.single.type, InteractionType.pass);
    expect(find.text('Ada'), findsNothing);
    expect(find.text('Ece'), findsOneWidget);
    expect(find.byType(MatchCelebration), findsNothing);
  });

  testWidgets('a closed sheet answers nothing', (t) async {
    await open(t, MembershipPlan.deluxe, {'Ada': like});
    await t.tap(find.text('Ada'));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(interests.sent, isEmpty);
    expect(find.text('Ada'), findsOneWidget);
  });

  testWidgets('windows fit a small phone with large text', (t) async {
    await open(t, MembershipPlan.deluxe, {'Uzunca Bir İsim': special},
        size: const Size(320, 568), scale: 2);
    await t.tap(find.text('Uzunca Bir İsim'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
