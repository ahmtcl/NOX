import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nox/app.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/moderation/application/report_controller.dart';
import 'package:nox/features/moderation/data/report_api.dart';
import 'package:nox/features/moderation/presentation/members_page.dart';
import 'package:nox/features/moderation/presentation/report_case_page.dart';
import 'package:nox/features/moderation/presentation/reports_page.dart';
import 'package:nox/features/onboarding/application/onboarding_providers.dart';
import 'package:nox/features/premium/domain/membership.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/safety/domain/safety_models.dart';
import 'package:nox/features/standing/application/standing_controller.dart';
import 'package:nox/features/standing/data/standing_repository.dart';

import 'hidden_chat_flow_test.dart' show CompletedOnboarding;

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'a', email: 'a@example.com', emailVerified: true));
}

class FakeStanding implements StandingRepository {
  FakeStanding([this.now]);
  Standing? now;
  var acknowledged = 0;
  final _changes = StreamController<Standing?>.broadcast();
  void set(Standing? next) => _changes.add(now = next);
  @override
  Stream<Standing?> watch(String uid) async* {
    yield now;
    yield* _changes.stream;
  }

  @override
  Future<void> acknowledge() async {
    acknowledged++;
    set(Standing(now!.status, now!.reason, seen: true));
  }
}

class FakeReports implements ReportApi {
  var items = const [
    ReportedMember(
        uid: 'b',
        name: 'Burak',
        age: 30,
        people: 2,
        urgent: true,
        reasons: [ReportReason.threat, ReportReason.spam]),
  ];
  var closed = <RestrictedMember>[];
  late ReportCase shown = reportCase();
  final sent = <String>[];
  ReportFailure? listFailure, decideFailure;

  @override
  Future<({int total, List<ReportedMember> items})> waiting() async {
    if (listFailure != null) throw listFailure!;
    return (total: items.length, items: items);
  }

  @override
  Future<ReportCase> open(String uid) async => shown;
  @override
  Future<void> decide(ReportCase shown, ReportAction action,
      {ReportReason? reason, int? days}) async {
    if (decideFailure != null) throw decideFailure!;
    sent.add('${shown.uid} ${action.name} ${reason?.name} $days');
    items = const [];
  }

  @override
  Future<List<RestrictedMember>> restricted() async => closed;
  @override
  Future<void> lift(String uid) async {
    sent.add('lift $uid');
    closed = [];
  }

  var found = const [
    FoundMember('b', name: 'Burak', age: 30, city: 'İzmir', restricted: true)
  ];
  ReportFailure? changeFailure;
  void _change(String what) {
    if (changeFailure != null) throw changeFailure!;
    sent.add(what);
  }

  @override
  Future<List<FoundMember>> find(String query) async {
    if (listFailure != null) throw listFailure!;
    sent.add('find $query');
    return found;
  }

  @override
  Future<void> removePhoto(String uid, String sha) async =>
      _change('photo $uid $sha');
  @override
  Future<void> clearTexts(String uid) async => _change('texts $uid');
  @override
  Future<void> grant(String uid, Grant grant) async =>
      _change('grant $uid ${grant.plan?.name} ${grant.days} '
          '${grant.swipes} ${grant.specials} ${grant.boosts}');
  @override
  Future<void> erase(String uid) async => _change('erase $uid');
}

final _picture = img.encodePng(img.Image(width: 3, height: 4));
ReportCase reportCase(
        {bool exists = true, Standing? restriction, bool reported = true}) =>
    ReportCase(
        uid: 'b',
        name: 'Burak',
        age: 30,
        exists: exists,
        waiting: reported ? 1 : 0,
        email: 'burak@example.com',
        plan: MembershipPlan.deluxe,
        extras: (swipes: 5, specials: 0, boosts: 0),
        texts: const ['Kısa bir söz'],
        photos: [
          (bytes: _picture, sha: 'one', removed: false),
          (bytes: _picture, sha: 'two', removed: true)
        ],
        restriction: restriction,
        reports: [
          if (reported)
            (
              id: 'r1',
              by: 0,
              reason: ReportReason.threat,
              details: 'Adresimi biliyor.',
              at: DateTime(2026, 1, 2, 3, 4)
            )
        ],
        reporters: const [
          (
            name: 'Ada',
            messages: [
              (byReported: true, text: 'Neredesin?', voice: null),
              (byReported: false, text: 'Yazma artık.', voice: null)
            ]
          )
        ],
        history: [
          (
            action: 'warn',
            reason: ReportReason.spam,
            days: null,
            at: DateTime(2026)
          )
        ]);

void main() {
  late FakeReports api;
  setUp(() => api = FakeReports());

  Future<void> open(WidgetTester t, Widget page, {double scale = 1}) async {
    t.view.physicalSize = const Size(360, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          reportApiProvider.overrideWithValue(api)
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
            home: page)));
    await t.pumpAndSettle();
  }

  /// The real app and router, to see what a decision does to the member.
  Future<ProviderContainer> app(WidgetTester t, FakeStanding standing,
      {FakeReports? reports}) async {
    t.view.physicalSize = const Size(400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = ProviderContainer(overrides: [
      authControllerProvider.overrideWith(_Auth.new),
      onboardingCompletionStoreProvider
          .overrideWithValue(CompletedOnboarding()),
      profileCompletionProvider.overrideWith((_) async => true),
      standingRepositoryProvider.overrideWithValue(standing),
      reportApiProvider.overrideWithValue(reports ?? api),
    ]);
    addTearDown(c.dispose);
    await c.read(profileCompletionProvider.future);
    c.read(appRouterProvider).go('/legal/terms');
    await t.pumpWidget(
        UncontrolledProviderScope(container: c, child: const NoxApp()));
    await t.pumpAndSettle();
    return c;
  }

  String location(ProviderContainer c) =>
      c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;

  group('standing', () {
    final now = DateTime(2026, 5, 1);
    test('reads what the server writes, and nothing out of a broken record',
        () {
      final until = Timestamp.fromDate(DateTime(2026, 5, 8));
      final s = Standing.fromFirestore(
          {'status': 'suspended', 'reason': 'scam', 'until': until})!;
      expect((s.reason, s.until), (ReportReason.scam, DateTime(2026, 5, 8)));
      expect(s.restrictsAt(now), isTrue);
      expect(s.restrictsAt(DateTime(2026, 5, 9)), isFalse);
      expect(
          Standing.fromFirestore(
                  {'status': 'closed', 'reason': 'scam', 'until': until})!
              .until,
          isNull);
      expect(Standing.fromFirestore(null), isNull);
      expect(Standing.fromFirestore({'status': 'odd'}), isNull);
    });
    test('a warning is shown until it is read and closes nothing', () {
      const fresh = Standing(StandingStatus.warned, ReportReason.spam);
      const read =
          Standing(StandingStatus.warned, ReportReason.spam, seen: true);
      expect((fresh.restrictsAt(now), fresh.noticeAt(now)), (false, true));
      expect(read.noticeAt(now), isFalse);
    });

    testWidgets('a suspension takes over the app, and the terms stay open',
        (t) async {
      final standing = FakeStanding();
      final c = await app(t, standing);
      c.read(appRouterProvider).go('/settings/reports');
      await t.pumpAndSettle();
      expect(location(c), '/settings/reports');
      standing.set(Standing(StandingStatus.suspended, ReportReason.scam,
          until: DateTime.now().add(const Duration(days: 7))));
      await t.pumpAndSettle();
      expect(location(c), '/standing');
      expect(find.text('Hesabın askıya alındı'), findsOneWidget);
      expect(find.text('Dolandırıcılık / para isteme'), findsOneWidget);
      expect(find.text('Anladım'), findsNothing);
      expect(find.text('Hesabımı sil'), findsOneWidget);
      c.read(appRouterProvider).go('/settings');
      await t.pumpAndSettle();
      expect(location(c), '/standing');
      await t.tap(find.text('Kullanım Koşulları'));
      await t.pumpAndSettle();
      expect(find.text('Kimler kullanabilir'), findsOneWidget);
      standing.set(null);
      await t.pump();
    });
    testWidgets('someone too young reads until when, not a decision',
        (t) async {
      final standing = FakeStanding(Standing(
          StandingStatus.suspended, ReportReason.underage,
          until: DateTime.now().add(const Duration(days: 500)),
          declared: true));
      final c = await app(t, standing);
      c.read(appRouterProvider).go('/home');
      await t.pumpAndSettle();
      expect(location(c), '/standing');
      expect(find.text('NOX 18 yaş ve üzeri içindir'), findsOneWidget);
      expect(find.text('Hesabın askıya alındı'), findsNothing);
      standing.set(null);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets('a warning goes away once it is read', (t) async {
      final standing = FakeStanding(
          const Standing(StandingStatus.warned, ReportReason.spam));
      final c = await app(t, standing);
      c.read(appRouterProvider).go('/settings/reports');
      await t.pumpAndSettle();
      expect(find.text('Bir uyarın var'), findsOneWidget);
      expect(find.text('Hesabımı sil'), findsNothing);
      await t.tap(find.text('Anladım'));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(standing.acknowledged, 1);
      expect(location(c), '/home');
      await t.pumpWidget(const SizedBox());
    });
    test('the app opens by itself when the time is over', () async {
      final standing = FakeStanding(Standing(
          StandingStatus.suspended, ReportReason.spam,
          until: DateTime.now().add(const Duration(milliseconds: 200))));
      final c = ProviderContainer(overrides: [
        authControllerProvider.overrideWith(_Auth.new),
        standingRepositoryProvider.overrideWithValue(standing),
      ]);
      addTearDown(c.dispose);
      final seen = <bool>[];
      c.listen(accountRestrictedProvider, (_, next) => seen.add(next));
      await c.read(standingProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(c.read(accountRestrictedProvider), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      expect(seen, [true, false]);
    });
  });

  group('members', () {
    Future<void> press(WidgetTester t, String text) async {
      if (find.text(text).evaluate().isEmpty) {
        await t.scrollUntilVisible(find.text(text), 200,
            scrollable: find.byType(Scrollable).hitTestable().first);
      }
      await t.ensureVisible(find.text(text).last);
      await t.pumpAndSettle();
      await t.tap(find.text(text).last);
      await t.pumpAndSettle();
    }

    testWidgets('finds a member and opens them without a report', (t) async {
      api.shown = reportCase(reported: false);
      final c = await app(t, FakeStanding());
      c.read(appRouterProvider).go('/settings/members');
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'b');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(api.sent, isEmpty);
      await t.enterText(find.byType(TextField), ' bur ');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(api.sent, ['find bur']);
      expect(find.text('Hesap kısıtlı'), findsOneWidget);
      await press(t, 'Burak, 30');
      expect(find.text('burak@example.com'), findsOneWidget);
      expect(find.text('Deluxe (süresiz) · Kaydırma 5'), findsOneWidget);
      expect(find.text('Sorun yok'), findsNothing);
      await press(t, 'İşlem yap');
      await press(t, 'Hesabı kapat');
      await press(t, 'Kararı uygula');
      expect(api.sent.last, 'b close other null');
    });
    testWidgets('says when nobody is found, and who may search', (t) async {
      api.found = const [];
      await open(t, const MembersPage());
      await t.enterText(find.byType(TextField), 'yok');
      await t.tap(find.byIcon(Icons.search));
      await t.pumpAndSettle();
      expect(find.text('Üye bulunamadı'), findsOneWidget);
      api.listFailure = const ReportFailure('accessDenied');
      await t.tap(find.byIcon(Icons.search));
      await t.pumpAndSettle();
      expect(find.text('Üye bulunamadı'), findsNothing);
      expect(find.text('Tekrar dene'), findsNothing);
    });
    testWidgets('removes the photo that is shown, and the texts, once asked',
        (t) async {
      await open(t, const ReportCasePage(uid: 'b'));
      expect(find.text('Gizli'), findsOneWidget);
      await press(t, 'Kaldır');
      await press(t, 'Vazgeç');
      expect(api.sent, isEmpty);
      await press(t, 'Kaldır');
      await t.tap(find.widgetWithText(FilledButton, 'Kaldır'));
      await t.pumpAndSettle();
      await press(t, 'Profil yazılarını sil');
      await t.tap(find.widgetWithText(FilledButton, 'Profil yazılarını sil'));
      await t.pumpAndSettle();
      expect(api.sent, ['photo b one', 'texts b']);
    });
    testWidgets('gives a plan without an end and extras', (t) async {
      await open(t, const ReportCasePage(uid: 'b'));
      await press(t, 'Plan veya hak ver');
      final give = find.widgetWithText(FilledButton, 'Ver');
      expect(t.widget<FilledButton>(give).onPressed, isNull);
      expect(find.text('Süresiz'), findsNothing);
      await press(t, 'Deluxe');
      await press(t, '1 yıl');
      await press(t, 'Süresiz');
      await press(t, '+1000');
      await press(t, 'Ver');
      expect(api.sent, ['grant b deluxe null 0 0 1000']);
      expect(find.text('Kaydedildi.'), findsOneWidget);
    });
    testWidgets('a time picked for a paid plan is not sent with the free one',
        (t) async {
      await open(t, const ReportCasePage(uid: 'b'));
      await press(t, 'Plan veya hak ver');
      await press(t, 'Basic');
      await press(t, '30 gün');
      await press(t, 'Ücretsiz');
      await press(t, 'Ver');
      expect(api.sent, ['grant b free null 0 0 0']);
    });
    testWidgets('lifts a restriction from the member itself', (t) async {
      api.shown = reportCase(
          restriction:
              const Standing(StandingStatus.closed, ReportReason.scam));
      await open(t, const ReportCasePage(uid: 'b'));
      await press(t, 'Kısıtlamayı kaldır');
      await t.tap(find.widgetWithText(FilledButton, 'Kısıtlamayı kaldır'));
      await t.pumpAndSettle();
      expect(api.sent, ['lift b']);
    });
    testWidgets('erases only after a clear yes, and never an administrator',
        (t) async {
      final c = await app(t, FakeStanding());
      c.read(appRouterProvider).go('/settings/reports/b');
      await t.pumpAndSettle();
      await press(t, 'Hesabı kalıcı sil');
      expect(find.text('Burak, 30 silinsin mi?'), findsOneWidget);
      expect(find.textContaining('Geri alınamaz'), findsOneWidget);
      await press(t, 'Vazgeç');
      expect(api.sent, isEmpty);
      final yes = find.widgetWithText(FilledButton, 'Hesabı kalıcı sil');
      api.changeFailure = const ReportFailure('administrator');
      await press(t, 'Hesabı kalıcı sil');
      await t.tap(yes);
      await t.pumpAndSettle();
      expect(find.textContaining('Yönetici hesapları'), findsOneWidget);
      expect(location(c), '/settings/reports/b');
      api.changeFailure = null;
      // The message lies over the end of the page until it goes away.
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await press(t, 'Hesabı kalıcı sil');
      await t.tap(yes);
      await t.pumpAndSettle();
      expect(api.sent, ['erase b']);
      expect(location(c), '/settings/reports');
    });
    testWidgets('all of it fits a small screen with large text', (t) async {
      await open(t, const ReportCasePage(uid: 'b'), scale: 2);
      expect(t.takeException(), isNull);
      await press(t, 'Plan veya hak ver');
      await press(t, 'Deluxe');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await open(t, const MembersPage(), scale: 2);
      await t.enterText(find.byType(TextField), 'bur');
      await t.tap(find.byIcon(Icons.search));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });

  group('administrator', () {
    testWidgets('sees who, why and how many, the dangerous ones marked',
        (t) async {
      await open(t, const ReportsPage());
      expect(find.text('1 üye inceleme bekliyor'), findsOneWidget);
      expect(find.text('Burak, 30'), findsOneWidget);
      expect(find.text('Öncelikli'), findsOneWidget);
      expect(find.text('2 kişi şikâyet etti'), findsOneWidget);
      expect(find.text('Tehdit veya güvenlik endişesi · Spam'), findsOneWidget);
    });
    testWidgets('an account without the right is told so', (t) async {
      api.listFailure = const ReportFailure('accessDenied');
      await open(t, const ReportsPage());
      expect(find.text('Şikâyetleri yalnızca yönetici inceleyebilir.'),
          findsOneWidget);
      expect(find.text('Tekrar dene'), findsNothing);
    });
    testWidgets('reads the report, the talk and the past, then suspends',
        (t) async {
      final c = await app(t, FakeStanding());
      c.read(appRouterProvider).go('/settings/reports');
      await t.pumpAndSettle();
      await t.tap(find.text('Burak, 30'));
      await t.pumpAndSettle();
      for (final text in const [
        'Adresimi biliyor.',
        'Neredesin?',
        'Yazma artık.',
        'Ada ile son mesajları',
        'Kısa bir söz'
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.textContaining('Uyarıldı · Spam'), findsOneWidget);
      await t.tap(find.text('İşlem yap'));
      await t.pumpAndSettle();
      final apply = find.widgetWithText(FilledButton, 'Kararı uygula');
      expect(t.widget<FilledButton>(apply).onPressed, isNull);
      await t.tap(find.text('7 gün askıya al'));
      await t.pumpAndSettle();
      await t.tap(apply);
      await t.pumpAndSettle();
      expect(api.sent, ['b suspend threat 7']);
      expect(find.text('Hesap askıya alındı.'), findsOneWidget);
      expect(find.text('Bekleyen şikâyet yok'), findsOneWidget);
    });
    testWidgets('a harmless report is closed with one tap', (t) async {
      final c = await app(t, FakeStanding());
      c.read(appRouterProvider).go('/settings/reports/b');
      await t.pumpAndSettle();
      await t.tap(find.text('Sorun yok'));
      await t.pumpAndSettle();
      expect(api.sent, ['b dismiss null null']);
      expect(location(c), '/settings/reports');
    });
    testWidgets('nothing can be done to a deleted account but closing',
        (t) async {
      api.shown = reportCase(exists: false);
      await open(t, const ReportCasePage(uid: 'b'));
      expect(
          t
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'İşlem yap'))
              .onPressed,
          isNull);
      expect(find.textContaining('Bu hesap silinmiş'), findsOneWidget);
    });
    testWidgets('a restricted member cannot be warned on top', (t) async {
      api.shown = reportCase(
          restriction:
              const Standing(StandingStatus.closed, ReportReason.scam));
      await open(t, const ReportCasePage(uid: 'b'));
      expect(find.text('Hesap kapalı'), findsOneWidget);
      await t.tap(find.text('İşlem yap'));
      await t.pumpAndSettle();
      expect(find.text('Uyar'), findsNothing);
      expect(find.text('Hesabı kapat'), findsOneWidget);
    });
    testWidgets('a failed decision says so and stays on the page', (t) async {
      api.decideFailure = const ReportFailure('unavailable');
      await open(t, const ReportCasePage(uid: 'b'));
      await t.tap(find.text('Sorun yok'));
      await t.pumpAndSettle();
      expect(find.textContaining('Kaydedilemedi'), findsOneWidget);
      expect(find.text('Adresimi biliyor.'), findsOneWidget);
    });
    testWidgets('a restriction is lifted only after a second yes', (t) async {
      api.closed = [
        RestrictedMember(
            'b',
            Standing(StandingStatus.suspended, ReportReason.scam,
                until: DateTime(2026, 5, 8, 9, 5)),
            name: 'Burak',
            age: 30)
      ];
      await open(t, const ReportsPage());
      await t.tap(find.text('Kısıtlı hesaplar'));
      await t.pumpAndSettle();
      expect(find.text('Askıda, açılacağı zaman: 08.05.2026 09:05'),
          findsOneWidget);
      await t.tap(find.text('Kısıtlamayı kaldır'));
      await t.pumpAndSettle();
      expect(api.sent, isEmpty);
      await t.tap(find.widgetWithText(FilledButton, 'Kısıtlamayı kaldır'));
      await t.pumpAndSettle();
      expect(api.sent, ['lift b']);
      expect(find.text('Kısıtlı hesap yok'), findsOneWidget);
    });
    testWidgets('large text fits', (t) async {
      await open(t, const ReportsPage(), scale: 2);
      await t.pumpWidget(const SizedBox());
      await open(t, const ReportCasePage(uid: 'b'), scale: 2);
      await t.tap(find.text('İşlem yap'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });

  group('server answers', () {
    test('a case is read whole, and a decision names what was shown', () async {
      final calls = <(String, Map<String, dynamic>)>[];
      final api = CallableReportApi(invoke: (name, data) async {
        calls.add((name, data));
        if (name != 'getReport') return {'done': true};
        return {
          'uid': 'b',
          'name': null,
          'age': 30,
          'exists': true,
          'waiting': 4,
          'texts': ['x'],
          'email': 'b@example.com',
          'plan': 'basic',
          'planUntil': 5,
          'extras': {'swipes': 1, 'specials': 2, 'boosts': 3},
          'photos': [
            {'sha': 's', 'removed': true, 'bytes': 'AQI='}
          ],
          'restriction': {'status': 'closed', 'reason': 'scam', 'until': null},
          'reports': [
            {'id': 'r1', 'by': 0, 'reason': 'odd', 'details': null, 'at': 5}
          ],
          'reporters': [
            {
              'name': 'Ada',
              'messages': [
                {'byReported': true, 'text': 'm', 'at': 1}
              ]
            }
          ],
          'history': [
            {'action': 'lift', 'reason': null, 'days': null, 'at': 1}
          ],
        };
      });
      final shown = await api.open('b');
      expect(shown.reports.single.reason, ReportReason.other);
      expect(shown.restriction!.status, StandingStatus.closed);
      expect(shown.reporters.single.messages.single.byReported, isTrue);
      expect((shown.plan, shown.planUntil),
          (MembershipPlan.basic, DateTime.fromMillisecondsSinceEpoch(5)));
      expect(shown.extras, (swipes: 1, specials: 2, boosts: 3));
      expect(
          (shown.photos.single.sha, shown.photos.single.removed), ('s', true));
      expect(shown.photos.single.bytes, [1, 2]);
      await api.grant('b', (
        plan: MembershipPlan.deluxe,
        days: null,
        swipes: 0,
        specials: 0,
        boosts: 50
      ));
      expect(calls.last.$1, 'grantMember');
      expect(calls.last.$2, {'uid': 'b', 'plan': 'deluxe', 'boosts': 50});
      await api.decide(shown, ReportAction.suspend,
          reason: ReportReason.scam, days: 30);
      expect(calls.last.$1, 'decideReport');
      expect(calls.last.$2, {
        'uid': 'b',
        'action': 'suspend',
        'reports': ['r1'],
        'reason': 'scam',
        'days': 30
      });
    });
    test('refusals keep their meaning', () async {
      Future<String> code(String code, [String? reason]) async {
        try {
          await CallableReportApi(
                  invoke: (_, __) => throw FirebaseFunctionsException(
                      code: code,
                      message: '',
                      details: reason == null ? null : {'reason': reason}))
              .lift('b');
        } on ReportFailure catch (e) {
          return e.code;
        }
        return '';
      }

      expect([
        await code('permission-denied'),
        await code('failed-precondition', 'administrator'),
        await code('failed-precondition', 'changed'),
        await code('unavailable')
      ], [
        'accessDenied',
        'administrator',
        'changed',
        'unavailable'
      ]);
    });
  });
}
