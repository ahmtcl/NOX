import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/discovery_filter_controller.dart';
import 'package:nox/features/discovery/application/trip_controller.dart';
import 'package:nox/features/discovery/data/trip_repository.dart';
import 'package:nox/features/discovery/domain/cities.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/presentation/discovery_filter_page.dart';
import 'package:nox/features/premium/application/membership_controller.dart';
import 'package:nox/features/premium/domain/membership.dart';
import 'package:nox/features/profile/application/personal_profile_provider.dart';
import 'package:nox/features/profile/domain/user_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'membership_test.dart' show FakeMembershipApi;

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'me', email: 'me@test.invalid', emailVerified: true));
}

class FakeTrips implements TripRepository {
  FakeTrips([this.now]);
  Trip? now;
  String? failure;
  final asked = <String?>[];
  final _changes = StreamController<Trip?>.broadcast();

  @override
  Stream<Trip?> watch(String uid) async* {
    yield now;
    yield* _changes.stream;
  }

  @override
  Future<void> set(String? city) async {
    asked.add(city);
    if (failure != null) throw TripFailure(failure!);
    now = city == null
        ? null
        : (city: city, until: DateTime.now().add(const Duration(days: 7)));
    _changes.add(now);
  }
}

Trip _to(String city, Duration left) =>
    (city: city, until: DateTime.now().add(left));

void main() {
  late ProviderContainer c;
  Future<void> open(WidgetTester t, FakeTrips trips,
      {MembershipPlan plan = MembershipPlan.deluxe,
      String? city = 'İstanbul',
      Size size = const Size(390, 3400),
      double scale = 1}) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final router = GoRouter(initialLocation: '/filters', routes: [
      GoRoute(path: '/home', builder: (_, __) => const Text('keşfet')),
      GoRoute(path: '/premium', builder: (_, __) => const Text('planlar')),
      GoRoute(
          path: '/filters', builder: (_, __) => const DiscoveryFilterPage()),
    ]);
    await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          tripRepositoryProvider.overrideWithValue(trips),
          membershipApiProvider.overrideWithValue(
              FakeMembershipApi(() async => Membership(plan: plan))),
          personalProfileProvider
              .overrideWith((_) async => UserProfile(uid: 'me', city: city)),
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
    c = ProviderScope.containerOf(t.element(find.byType(DiscoveryFilterPage)));
  }

  testWidgets('a city is chosen, changed and left again', (t) async {
    final trips = FakeTrips();
    await open(t, trips);
    expect(find.textContaining('İstanbul ile'), findsOneWidget);
    await t.tap(find.text('Şehir Seç'));
    await t.pumpAndSettle();
    // One's own city is no other city.
    await t.enterText(find.byType(TextField), 'ist');
    await t.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'İstanbul'), findsNothing);
    await t.enterText(find.byType(TextField), 'izm');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ListTile, 'İzmir'));
    await t.pumpAndSettle();
    expect(trips.asked, ['izmir']);
    expect(find.text('İzmir'), findsOneWidget);
    expect(find.text('7 gün sonra kendiliğinden kapanır.'), findsOneWidget);
    // Distance is measured from there, nearby unless chosen otherwise.
    expect(find.textContaining('İzmir ile'), findsOneWidget);
    expect(find.text('100 km'), findsOneWidget);
    expect(find.text('Herkesi Göster'), findsNothing);
    expect(find.text('Başka şehirde keşfederken kullanılmaz.'), findsOneWidget);
    t.widget<Slider>(find.byType(Slider).first).onChanged!(1000);
    await t.pump();
    expect(find.text('Tüm Türkiye'), findsNWidgets(2));
    await t.tap(find.text('1 Filtreyi Uygula'));
    await t.pumpAndSettle();
    expect(c.read(discoveryFilterProvider).requireValue.distanceKm, 1000);
  });

  testWidgets('going home ends it; a failure is said and changes nothing',
      (t) async {
    final trips = FakeTrips(_to('mus', const Duration(hours: 5)));
    await open(t, trips);
    expect(find.text('Muş'), findsOneWidget);
    expect(find.text('Bugün kendiliğinden kapanır.'), findsOneWidget);
    trips.failure = 'failed';
    await t.tap(find.text('Kendi Şehrime Dön'));
    await t.pumpAndSettle();
    expect(find.textContaining('Şehir değiştirilemedi'), findsOneWidget);
    expect(find.text('Muş'), findsOneWidget);
    trips.failure = null;
    await t.tap(find.text('Kendi Şehrime Dön'));
    await t.pumpAndSettle();
    expect(trips.asked, [null, null]);
    expect(find.text('Muş'), findsNothing);
    expect(find.textContaining('Şehir değiştirilemedi'), findsNothing);
    expect(find.text('Şehir Seç'), findsOneWidget);
  });

  testWidgets('without Deluxe, or once over, it does not count', (t) async {
    await open(t, FakeTrips(_to('izmir', const Duration(days: 3))),
        plan: MembershipPlan.basic);
    expect(c.read(tripProvider), isNull);
    expect(find.text('Şehri Değiştir'), findsNothing);
    await t.tap(find.text('Başka şehirde keşfet'));
    await t.pumpAndSettle();
    expect(find.text('planlar'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await open(t, FakeTrips(_to('izmir', const Duration(minutes: -1))));
    expect(c.read(tripProvider), isNull);
    expect(find.text('Şehir Seç'), findsOneWidget);
  });

  testWidgets('it fits a small phone with large text', (t) async {
    await open(t, FakeTrips(_to('afyonkarahisar', const Duration(days: 7))),
        size: const Size(320, 5000), scale: 2);
    expect(find.text('Afyonkarahisar'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('a card names where someone is headed', () {
    PublicProfile card(Object? trip, [String? city = 'Ankara']) =>
        PublicProfile.fromFirestore({'uid': 'b', 'city': city, 'trip': trip});
    expect(card('izmir').placeOr(true), 'Ankara · Yakında İzmir’de');
    expect(card('izmir').placeOr(false), 'Ankara · Soon in İzmir');
    expect(card('izmir', null).placeOr(true), 'Yakında İzmir’de');
    expect(card(null).placeOr(true), 'Ankara');
    expect(card('berlin').placeOr(true), 'Ankara');
    expect(card(null, '').placeOr(true), isNull);
    expect(card('izmir').toFirestore().containsKey('trip'), isFalse);
    expect([
      for (final id in [
        'mus',
        'igdir',
        'sinop',
        'ordu',
        'gumushane',
        'hakkari'
      ])
        inCity(turkishCities[id]!)
    ], [
      'Muş’ta',
      'Iğdır’da',
      'Sinop’ta',
      'Ordu’da',
      'Gümüşhane’de',
      'Hakkâri’de'
    ]);
  });

  test('a broken record is no trip', () {
    final until = Timestamp.now();
    expect(
        tripFromFirestore({
          'trip': {'city': 'van', 'until': until}
        })?.city,
        'van');
    for (final trip in [
      null,
      'van',
      {'city': 'berlin', 'until': until},
      {'city': 'van'}
    ]) {
      expect(tripFromFirestore({'trip': trip}), isNull);
    }
  });
}
