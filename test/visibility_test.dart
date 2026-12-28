import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/domain/discovery_filter.dart';
import 'package:nox/features/discovery/domain/discovery_repository.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/premium/application/membership_controller.dart';
import 'package:nox/features/premium/data/membership_api.dart';
import 'package:nox/features/premium/domain/membership.dart';
import 'package:nox/features/visibility/application/presence_controller.dart';
import 'package:nox/features/visibility/data/presence_repository.dart';

import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/account_repository.dart';
import 'package:nox/features/profile/application/profile_setup_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hidden_chat_flow_test.dart' as hidden;
import 'personal_profile_test.dart' as profile;

class FakePresence implements PresenceRepository {
  FakePresence([this.now = const Presence(PresenceMode.open)]);
  Presence now;
  String? fails;
  final calls = <String>[];
  final _changes = StreamController<Presence>.broadcast();
  void put(Presence next) => _changes.add(now = next);
  @override
  Stream<Presence> watch(String uid) async* {
    yield now;
    yield* _changes.stream;
  }

  @override
  Future<void> comeBack() async {
    calls.add('back');
    put(Presence(now.back));
  }

  @override
  Future<void> set(PresenceMode mode, {int? days}) async {
    calls.add('${mode.name} $days');
    if (fails case final code?) throw PresenceFailure(code);
    put(Presence(mode,
        until: days == null ? null : DateTime.now().add(Duration(days: days))));
  }
}

class _Account implements AccountRepository {
  @override
  bool get usesPassword => true;
  @override
  Future<void> deleteAccount({String? password}) async =>
      throw StateError('not asked for');
}

class _Plan implements MembershipApi {
  _Plan(this.plan);
  MembershipPlan plan;
  @override
  Future<Membership> load() async => Membership(plan: plan);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _People implements DiscoveryRepository {
  var loads = 0;
  bool away = false;
  @override
  Future<DiscoveryPage> getDiscoveryProfiles(
      {required String currentUid,
      Object? cursor,
      int pageSize = 10,
      DiscoveryFilter filter = const DiscoveryFilter()}) async {
    loads++;
    return const DiscoveryPage(profiles: []);
  }

  @override
  Future<Map<String, PublicProfile>> getPublicProfilesByIds(
          Set<String> uids) async =>
      {
        for (final uid in uids)
          uid: PublicProfile.fromFirestore(
              {'uid': uid, 'displayName': 'Elif', if (away) 'away': true})
      };
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late FakePresence presence;
  late _Plan plan;
  late _People people;
  late hidden.Fixture f;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    presence = FakePresence();
    plan = _Plan(MembershipPlan.free);
    people = _People();
    f = hidden.Fixture();
  });
  Future<ProviderContainer> open(WidgetTester t, String? path,
      {bool large = false}) {
    t.view.physicalSize = Size(large ? 320 : 400, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final extra = [
      presenceRepositoryProvider.overrideWithValue(presence),
      membershipApiProvider.overrideWithValue(plan),
      discoveryRepositoryProvider.overrideWithValue(people),
      accountRepositoryProvider.overrideWithValue(_Account()),
      profileRepositoryProvider.overrideWithValue(profile.Repository()),
    ];
    return path == null
        ? f.open(t, extra: extra)
        : f.open(t, path: path, keyboard: large, extra: extra);
  }

  test('reads what the server keeps', () {
    final now = DateTime(2026, 5, 1);
    PresenceMode mode(Map<String, dynamic>? data) =>
        Presence.fromFirestore(data).modeAt(now);
    expect(mode(null), PresenceMode.open);
    expect(mode({'discoveryEnabled': true}), PresenceMode.open);
    expect(mode({'discoveryEnabled': false}), PresenceMode.away);
    Map<String, dynamic> away(DateTime? until) => {
          'visibility': {
            'mode': 'away',
            'until': until == null ? null : Timestamp.fromDate(until)
          }
        };
    expect(mode(away(null)), PresenceMode.away);
    expect(mode(away(DateTime(2026, 5, 2))), PresenceMode.away);
    expect(mode(away(DateTime(2026, 4, 30))), PresenceMode.open);
    expect(
        mode({
          'visibility': {'mode': 'incognito'}
        }),
        PresenceMode.incognito);
    expect(
        mode({
          'visibility': {'mode': 'later'}
        }),
        PresenceMode.open);
  });

  testWidgets('a break is chosen with its length', (t) async {
    await open(t, '/settings/visibility');
    await t.tap(find.text('Ara ver'));
    await t.pumpAndSettle();
    await t.tap(find.text('1 gün'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.textContaining('Dönüş:'), findsOneWidget);
    await t.tap(find.text('Ben dönene kadar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    await t.tap(find.text('Herkese görün'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(presence.calls, ['away 1', 'away null', 'open null']);
  });

  testWidgets('incognito leads to Deluxe, or is saved with it', (t) async {
    await open(t, '/settings/visibility', large: true);
    await t.tap(find.textContaining('Görünmez ·'));
    await t.pumpAndSettle();
    expect(find.text('Kaydet'), findsNothing);
    expect(find.text('Deluxe’a bak'), findsOneWidget);
    expect(t.takeException(), isNull);
    expect(presence.calls, isEmpty);
  });
  testWidgets('with Deluxe incognito is saved; a refusal is told', (t) async {
    plan.plan = MembershipPlan.deluxe;
    presence.fails = 'premiumRequired';
    await open(t, '/settings/visibility');
    await t.tap(find.textContaining('Görünmez ·'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(presence.calls, ['incognito null']);
    expect(find.textContaining('Deluxe planına dahildir'), findsOneWidget);
  });

  testWidgets('discovery rests during a break and comes back', (t) async {
    presence.now = Presence(PresenceMode.away,
        until: DateTime.now().add(const Duration(days: 2)));
    await open(t, '/home');
    expect(find.text('Ara verdin'), findsOneWidget);
    expect(find.textContaining('Dönüş:'), findsOneWidget);
    final before = people.loads;
    await t.tap(find.text('Geri dön'));
    await t.pumpAndSettle();
    expect(presence.calls, ['back']);
    expect(find.text('Ara verdin'), findsNothing);
    expect(people.loads, greaterThan(before));
    // Leaves no timer behind.
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a break ends by the clock while the app is open', (t) async {
    presence.now = Presence(PresenceMode.away,
        until: DateTime.now().add(const Duration(seconds: 2)));
    final c = await open(t, '/home');
    expect(find.text('Ara verdin'), findsOneWidget);
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2100)));
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(c.read(deckClosedProvider), isNull);
    expect(find.text('Ara verdin'), findsNothing);
  });

  testWidgets('a break from incognito never ends in the open', (t) async {
    final over = {
      'visibility': {
        'mode': 'away',
        'until': Timestamp.fromDate(DateTime(2026)),
        'back': 'incognito'
      }
    };
    expect(Presence.fromFirestore(over).modeAt(DateTime(2027)),
        PresenceMode.incognito);
    presence.now =
        const Presence(PresenceMode.away, back: PresenceMode.incognito);
    await open(t, '/home');
    await t.tap(find.text('Geri dön'));
    await t.pumpAndSettle();
    expect(find.text('Seni gizli tuttuk'), findsOneWidget);
  });

  testWidgets('an ended plan asks before anyone sees them', (t) async {
    presence.now = const Presence(PresenceMode.incognito);
    await open(t, '/home');
    expect(find.text('Seni gizli tuttuk'), findsOneWidget);
    expect(presence.calls, isEmpty);
    await t.tap(find.text('Herkese görün'));
    await t.pumpAndSettle();
    expect(presence.calls, ['open null']);
  });
  testWidgets('with Deluxe an incognito member goes on browsing', (t) async {
    plan.plan = MembershipPlan.deluxe;
    presence.now = const Presence(PresenceMode.incognito);
    await open(t, '/home');
    expect(find.text('Seni gizli tuttuk'), findsNothing);
    expect(people.loads, greaterThan(0));
  });

  testWidgets('the chat says that the other one is away', (t) async {
    await open(t, null);
    expect(find.textContaining('şu an ara verdi'), findsNothing);
    people.away = true;
    f = hidden.Fixture();
    await t.pumpWidget(const SizedBox());
    await open(t, null);
    expect(find.textContaining('Elif şu an ara verdi'), findsOneWidget);
  });

  testWidgets('deleting offers a break first', (t) async {
    await open(t, '/settings');
    await t.ensureVisible(find.text('Hesabımı sil'));
    await t.tap(find.text('Hesabımı sil'));
    await t.pumpAndSettle();
    await t.tap(find.text('Silmek yerine ara ver'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Herkese görün'), findsOneWidget);
  });
}
