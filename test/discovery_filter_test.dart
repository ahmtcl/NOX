import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/application/discovery_filter_controller.dart';
import 'package:nox/features/discovery/data/firestore_discovery_repository.dart';
import 'package:nox/features/discovery/domain/cities.dart';
import 'package:nox/features/discovery/domain/common_ground.dart';
import 'package:nox/features/discovery/domain/discovery_filter.dart';
import 'package:nox/features/discovery/domain/discovery_repository.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/presentation/discovery_filter_page.dart';
import 'package:nox/features/premium/application/membership_controller.dart';
import 'package:nox/features/premium/domain/membership.dart';
import 'package:nox/features/profile/application/personal_profile_provider.dart';
import 'package:nox/features/profile/application/profile_setup_controller.dart';
import 'package:nox/features/profile/domain/profile_setup_catalog.dart';
import 'package:nox/features/profile/domain/user_profile.dart';
import 'package:nox/features/profile/presentation/city_field.dart';
import 'package:nox/features/safety/application/safety_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'membership_test.dart' show FakeMembershipApi, NoFirestore;
import 'personal_profile_test.dart' as profile;

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'me', email: 'me@test.invalid', emailVerified: true));
}

class _Discovery implements DiscoveryRepository {
  final asked = <(Object?, Map<String, Object>)>[];
  final pages = <DiscoveryPage>[];
  @override
  Future<DiscoveryPage> getDiscoveryProfiles(
      {required String currentUid,
      Object? cursor,
      int pageSize = 10,
      DiscoveryFilter filter = const DiscoveryFilter()}) async {
    asked.add((cursor, filter.toRequest()));
    return pages.isEmpty
        ? const DiscoveryPage(profiles: [])
        : pages.removeAt(0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ProviderContainer c;
  Future<void> open(WidgetTester t, MembershipPlan plan,
      {String? city = 'Kadıköy / istanbul',
      Size size = const Size(390, 3000),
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
    await c.read(discoveryFilterProvider.future);
    await t.pumpAndSettle();
  }

  DiscoveryFilter saved() => c.read(discoveryFilterProvider).requireValue;

  testWidgets('a free member uses distance; the rest leads to the plans',
      (t) async {
    await open(t, MembershipPlan.free);
    expect(find.text('Basic'), findsNWidgets(3));
    expect(find.text('Deluxe'), findsNWidgets(4));
    expect(find.byType(RangeSlider), findsNothing);
    expect(find.textContaining('İstanbul ile'), findsOneWidget);
    expect(find.text('Tüm Türkiye'), findsNWidgets(2));
    final slider = find.byType(Slider);
    await t.drag(slider, const Offset(-120, 0));
    await t.pump();
    final km = t.widget<Slider>(slider).value.round();
    expect(km, inExclusiveRange(0, 1000));
    expect(find.text('$km km'), findsOneWidget);
    await t.tap(find.text('1 Filtreyi Uygula'));
    await t.pumpAndSettle();
    expect(find.text('keşfet'), findsOneWidget);
    expect(saved().toJson(), {'distanceKm': km});
    final stored = (await SharedPreferences.getInstance())
        .getString('discovery_filter_me');
    expect(jsonDecode(stored!), {'distanceKm': km});
  });

  testWidgets('the slider ends are the own city and no limit', (t) async {
    await open(t, MembershipPlan.free);
    void to(double v) => t.widget<Slider>(find.byType(Slider)).onChanged!(v);
    to(0);
    await t.pump();
    await t.tap(find.text('1 Filtreyi Uygula'));
    await t.pumpAndSettle();
    expect(saved().distanceKm, 0);
    await open(t, MembershipPlan.free);
    to(200);
    await t.pump();
    to(1000);
    await t.pump();
    expect(find.text('Herkesi Göster'), findsOneWidget);
  });

  testWidgets('a locked filter opens the plans', (t) async {
    await open(t, MembershipPlan.free);
    await t.tap(find.text('Şehirler'));
    await t.pumpAndSettle();
    expect(find.text('planlar'), findsOneWidget);
  });

  testWidgets('Basic opens age, cities and interests', (t) async {
    await open(t, MembershipPlan.basic);
    expect(find.text('Basic'), findsNothing);
    expect(find.text('Deluxe'), findsNWidgets(4));
    expect(find.byType(RangeSlider), findsOneWidget);
    t
        .widget<RangeSlider>(find.byType(RangeSlider))
        .onChanged!(const RangeValues(25, 35));
    await t.pump();
    expect(find.text('Yaş aralığı: 25 – 35'), findsOneWidget);
    await t.tap(find.text('Kitap'));
    await t.pump();
    await t.tap(find.text('Şehir seç'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'izm');
    await t.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsOneWidget);
    await t.tap(find.text('İzmir'));
    await t.pump();
    await t.tap(find.text('1 Şehri Seç'));
    await t.pumpAndSettle();
    await t.tap(find.text('3 Filtreyi Uygula'));
    await t.pumpAndSettle();
    expect(saved().toJson(), {
      'minAge': 25,
      'maxAge': 35,
      'cities': ['izmir'],
      'interests': ['Kitap']
    });
  });

  testWidgets('Deluxe has every filter and clears them all', (t) async {
    await open(t, MembershipPlan.deluxe);
    expect(find.byIcon(Icons.lock_rounded), findsNothing);
    for (final label in ['Son 3 günde aktif', 'Fotoğrafı var', 'En az 5']) {
      await t.tap(find.text(label));
      await t.pump();
    }
    expect(find.text('3 Filtreyi Uygula'), findsOneWidget);
    await t.tap(find.text('Temizle'));
    await t.pump();
    expect(find.text('Herkesi Göster'), findsOneWidget);
  });

  testWidgets('without a known city distance asks for one', (t) async {
    await open(t, MembershipPlan.free, city: 'Berlin');
    expect(find.text('Şehrini Ekle'), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('filters fit a small phone with large text', (t) async {
    await open(t, MembershipPlan.deluxe, size: const Size(320, 568), scale: 2);
    await t.drag(
        find.byType(SingleChildScrollView).first, const Offset(0, -4000));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('the city field offers provinces while typing', (t) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final changes = <String>[];
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CityField(
                controller: controller,
                label: 'Şehir',
                maxLength: 40,
                onChanged: changes.add))));
    await t.enterText(find.byType(TextFormField), 'canak');
    await t.pumpAndSettle();
    await t.tap(find.text('Çanakkale'));
    await t.pumpAndSettle();
    expect(controller.text, 'Çanakkale');
    expect(changes.last, 'Çanakkale');
  });

  test('a new filter starts a new list; boosted people lead and come once',
      () async {
    SharedPreferences.setMockInitialValues({});
    final discovery = _Discovery()
      ..pages.add(const DiscoveryPage(profiles: [
        PublicProfile(uid: 'x', lifeGoals: ['love']),
        PublicProfile(uid: 'boosted', boosted: true)
      ], cursor: 'x'))
      ..pages.add(const DiscoveryPage(
          profiles: [PublicProfile(uid: 'boosted'), PublicProfile(uid: 'y')]));
    final c = ProviderContainer(overrides: [
      authControllerProvider.overrideWith(_Auth.new),
      discoveryRepositoryProvider.overrideWithValue(discovery),
      safetyRepositoryProvider.overrideWithValue(profile.Safety()),
      profileRepositoryProvider.overrideWithValue(profile.Repository()
        ..profile = const UserProfile(uid: 'me', lifeGoals: ['love'])),
    ]);
    addTearDown(c.dispose);
    c.listen(discoveryControllerProvider, (_, __) {});
    expect((await c.read(discoveryControllerProvider.future)).map((p) => p.uid),
        ['boosted', 'x']);
    await c.read(discoveryControllerProvider.notifier).loadMore();
    expect(c.read(discoveryControllerProvider).requireValue.map((p) => p.uid),
        ['boosted', 'x', 'y']);
    await c
        .read(discoveryFilterProvider.notifier)
        .apply(const DiscoveryFilter(distanceKm: 0));
    await c.read(discoveryControllerProvider.future);
    expect(discovery.asked.last.$1, isNull);
    expect(discovery.asked.last.$2, {'distanceKm': 0});
  });

  test('the request carries answers instead of category names', () async {
    Map<String, dynamic>? sent;
    final repository = FirestoreDiscoveryRepository(
        firestore: NoFirestore(),
        anonymousInvoke: (data) async {
          sent = data;
          return {'profiles': <Object>[], 'nextCursor': null};
        });
    await repository.getDiscoveryProfiles(currentUid: 'me');
    expect(sent!.containsKey('filter'), isFalse);
    await repository.getDiscoveryProfiles(
        currentUid: 'me',
        filter: const DiscoveryFilter(interests: {'Yemek', 'Müzik'}));
    final ids = (sent!['filter'] as Map)['interests'] as List;
    expect(ids, containsAll(['cooking', 'jazz']));
    // The server accepts at most sixty.
    final everything =
        DiscoveryFilter(interests: interestCategories.keys.toSet());
    expect((everything.toRequest()['interests']! as List).length,
        lessThanOrEqualTo(60));
  });

  test('every answer behind a category exists', () {
    final known = {
      for (final q in profileQuestions) ...q.choices.map((choice) => choice.id)
    };
    for (final ids in interestCategories.values) {
      expect(known.containsAll(ids), isTrue,
          reason: '${ids.difference(known)}');
    }
  });

  test('phone and server know the same cities', () {
    final server = (jsonDecode(File('functions/cities.json').readAsStringSync())
            as Map<String, dynamic>)
        .keys;
    expect(turkishCities.keys, server);
    for (final MapEntry(:key, :value) in turkishCities.entries) {
      expect(cityId(value), key);
      expect(cityId(value.toUpperCase()), key, reason: value);
    }
    expect(cityId('Kadıköy, İSTANBUL'), 'istanbul');
    expect(cityId('Urfa'), 'sanliurfa');
    expect(cityId('Berlin'), isNull);
    expect(cityId(null), isNull);
  });

  test('a damaged saved filter still opens within the limits', () {
    final f = DiscoveryFilter.fromJson({
      'minAge': 5,
      'maxAge': 200,
      'interests': ['Yok', 'Kitap']
    });
    expect(f.toJson(), {
      'interests': ['Kitap']
    });
  });
}
