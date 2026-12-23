import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/domain/anonymous_alias.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/presentation/discovery_page.dart';
import 'package:nox/features/interest/application/interest_controller.dart';
import 'package:nox/features/interest/domain/interaction.dart';
import 'package:nox/features/interest/domain/interest_repository.dart';
import 'package:nox/features/match/application/match_controller.dart';
import 'package:nox/features/match/domain/match.dart';
import 'package:nox/features/match/domain/match_repository.dart';
import 'package:nox/features/splash/presentation/welcome_page.dart';

final _card = '${anonymousAlias('profile-1')}, 26';

void main() {
  testWidgets(
      'discovery heading wraps fully and anonymous card has no forced empty height',
      (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final harness = _Harness();
    await tester.pumpWidget(harness.app(textScale: 2));
    await tester.pumpAndSettle();
    final heading =
        find.text(AppLocalizations(const Locale('tr')).discoveryTitle);
    final text = tester.widget<Text>(heading);
    expect(text.softWrap, true);
    expect(text.overflow, TextOverflow.visible);
    final rect = tester.getRect(heading);
    final appBar = tester.getRect(find.byType(AppBar));
    expect(tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        WelcomePage.cream);
    expect(rect.top, greaterThanOrEqualTo(appBar.top));
    expect(rect.bottom, lessThanOrEqualTo(appBar.bottom));
    expect(rect.right, lessThanOrEqualTo(320));
    await tester.scrollUntilVisible(find.text(_card), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final cards = tester.widgetList<Container>(find.byType(Container)).where(
        (c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).borderRadius ==
                BorderRadius.circular(26));
    expect(cards, isNotEmpty);
    expect(cards.every((c) => c.constraints?.minHeight != 360), true);
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('discovery never renders or blurs another participant photo',
      (tester) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.byType(ImageFiltered), findsNothing);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.textContaining('https://'), findsNothing);
    await tester.tap(find.text(_card));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    await tester.tap(
        find.byTooltip(AppLocalizations(const Locale('tr')).safetyOptions));
    await tester.pumpAndSettle();
    expect(find.text(AppLocalizations(const Locale('tr')).discoveryBlock),
        findsOneWidget);
    expect(find.text(AppLocalizations(const Locale('tr')).discoveryReport),
        findsOneWidget);
  });
  testWidgets('discovery loading empty error and retry remain available',
      (tester) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final controller = harness.container
        .read(discoveryControllerProvider.notifier) as _TestDiscoveryController;
    controller.show(const AsyncLoading());
    await tester.pump();
    expect(find.text(_card), findsNothing);
    controller.show(const AsyncData([]));
    await tester.pumpAndSettle();
    final l = AppLocalizations(const Locale('tr'));
    expect(find.text(l.discoveryEmpty), findsOneWidget);
    controller.show(AsyncError(Exception('failed'), StackTrace.empty));
    await tester.pumpAndSettle();
    expect(find.text(l.discoveryError), findsOneWidget);
    await tester.tap(find.text(l.profileRetry));
    await tester.pumpAndSettle();
    expect(find.text(_card), findsOneWidget);
  });
  testWidgets('discovery small screen supports large text and actions',
      (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final harness = _Harness();
    await tester.pumpWidget(harness.app(textScale: 2));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Özel İlgi'), 120,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('Discovery card shows its three interaction actions',
      (tester) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    expect(find.text('Geç'), findsOneWidget);
    expect(find.text('İlgimi Çekti'), findsOneWidget);
    expect(find.text('Özel İlgi'), findsOneWidget);
  });

  testWidgets('Pass sends an interaction and removes the local profile',
      (tester) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Geç'));
    await tester.tap(find.text('Geç'));
    await tester.pumpAndSettle();

    expect(harness.repository.items.single.type, InteractionType.pass);
    expect(harness.container.read(discoveryControllerProvider).valueOrNull,
        isEmpty);
  });

  testWidgets('Like sends an interaction and removes the local profile',
      (tester) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('İlgimi Çekti'));
    await tester.tap(find.text('İlgimi Çekti'));
    await tester.pumpAndSettle();

    expect(harness.repository.items.single.type, InteractionType.like);
    expect(harness.container.read(discoveryControllerProvider).valueOrNull,
        isEmpty);
  });

  testWidgets('failed Like keeps the card, shows error and permits retry',
      (tester) async {
    final harness = _Harness(shouldFail: true);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('İlgimi Çekti'));
    await tester.tap(find.text('İlgimi Çekti'));
    await tester.pumpAndSettle();
    expect(find.text(_card), findsOneWidget);
    expect(find.text(AppLocalizations(const Locale('tr')).discoveryError),
        findsOneWidget);
    expect(harness.container.read(interestControllerProvider).hasError, true);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('İlgimi Çekti'));
    await tester.pumpAndSettle();
    expect(find.text(_card), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Free user sees the Special Interest premium gate',
      (tester) async {
    final harness = _Harness(isPremium: false);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Özel İlgi'));
    await tester.tap(find.text('Özel İlgi'));
    await tester.pumpAndSettle();

    expect(find.text('Bu kişiye diğerlerinden farklı olduğunu hissettir.'),
        findsOneWidget);
    expect(find.text("Premium'u Keşfet"), findsOneWidget);
    expect(find.text('Şimdi Değil'), findsOneWidget);
    expect(harness.repository.items, isEmpty);
  });

  testWidgets('Premium user sees the Special Interest reason sheet',
      (tester) async {
    final harness = _Harness(isPremium: true);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    await _openReasonSheet(tester);

    expect(find.text('Neden özellikle ilgini çekti?'), findsOneWidget);
    expect(find.textContaining('Bir neden seç.'), findsOneWidget);
    expect(find.text('Kişiliği'), findsOneWidget);
    expect(find.text('Mizahı'), findsOneWidget);
    expect(find.text('Müzik zevki'), findsOneWidget);
    expect(find.text('Yaşam tarzı'), findsOneWidget);
    expect(find.text('Profil enerjisi'), findsOneWidget);
    expect(find.text('Genel olarak ilgimi çekti'), findsOneWidget);
  });

  testWidgets('Only one reason can be selected and submit enables afterwards',
      (tester) async {
    final harness = _Harness(isPremium: true);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await _openReasonSheet(tester);

    var submit = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Özel İlgi Gönder'));
    expect(submit.onPressed, isNull);

    await tester.tap(find.text('Kişiliği'));
    await tester.pump();
    await tester.tap(find.text('Mizahı'));
    await tester.pump();

    submit = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Özel İlgi Gönder'));
    expect(submit.onPressed, isNotNull);
    expect(find.bySemanticsLabel('Kişiliği, seçilmedi'), findsOneWidget);
    expect(find.bySemanticsLabel('Mizahı, seçildi'), findsOneWidget);
  });

  testWidgets('Special Interest submits selected reason and removes profile',
      (tester) async {
    final harness = _Harness(isPremium: true);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await _openReasonSheet(tester);
    await tester.tap(find.text('Müzik zevki'));
    await tester.pump();
    await tester.tap(find.text('Özel İlgi Gönder'));
    await tester.pumpAndSettle();

    final item = harness.repository.items.single;
    expect(item.type, InteractionType.specialInterest);
    expect(item.reason, SpecialInterestReason.music);
    expect(harness.container.read(discoveryControllerProvider).valueOrNull,
        isEmpty);
    expect(find.text('✦ Özel İlgi gönderildi.'), findsOneWidget);
  });

  testWidgets('Special Interest prevents duplicate submits while loading',
      (tester) async {
    final completer = Completer<void>();
    final harness = _Harness(isPremium: true, submitCompleter: completer);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await _openReasonSheet(tester);
    await tester.tap(find.text('Kişiliği'));
    await tester.pump();
    await tester.tap(find.text('Özel İlgi Gönder'));
    await tester.pump();

    expect(find.text('Yükleniyor.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Yükleniyor.'));
    await tester.pump();
    expect(harness.repository.items, hasLength(1));

    completer.complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Special Interest repository failure keeps sheet open and is safe',
      (tester) async {
    final harness = _Harness(isPremium: true, shouldFail: true);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await _openReasonSheet(tester);
    await tester.tap(find.text('Kişiliği'));
    await tester.pump();
    await tester.tap(find.text('Özel İlgi Gönder'));
    await tester.pumpAndSettle();

    expect(
        find.text('Özel İlgi gönderilemedi. Tekrar deneyin.'), findsOneWidget);
    expect(find.text('Neden özellikle ilgini çekti?'), findsOneWidget);
    expect(harness.container.read(discoveryControllerProvider).valueOrNull,
        hasLength(1));
  });

  test('Special Interest localization supports Turkish and English', () {
    final turkish = AppLocalizations(const Locale('tr'));
    final english = AppLocalizations(const Locale('en'));

    expect(turkish.discoverySpecialInterestSend, 'Özel İlgi Gönder');
    expect(english.discoverySpecialInterestSend, 'Send Special Interest');
    expect(english.discoverySpecialInterestReason(SpecialInterestReason.humor),
        'Humor');
  });

  testWidgets('incoming interest card shows real like and special counts',
      (tester) async {
    final harness = _Harness(
        summary: const IncomingInterestSummary(likes: 4, specialInterests: 1));
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    expect(find.text('✨ Sana İlgi Var'), findsOneWidget);
    expect(find.text('4 kişi seni beğendi.'), findsOneWidget);
    expect(find.text('✦ 1 kişi sana Özel İlgi gönderdi.'), findsOneWidget);
  });

  testWidgets('incoming card hides zero special interest count',
      (tester) async {
    final harness = _Harness(summary: const IncomingInterestSummary(likes: 2));
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    expect(find.text('2 kişi seni beğendi.'), findsOneWidget);
    expect(find.textContaining('sana Özel İlgi gönderdi.'), findsNothing);
  });

  testWidgets('incoming card shows its positive empty state', (tester) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    expect(find.text('Henüz sana ulaşan bir ilgi yok.'), findsOneWidget);
    expect(find.text('Belki de ilk kıvılcım birazdan gelir.'), findsOneWidget);
  });

  testWidgets('incoming card renders a skeleton while the summary loads',
      (tester) async {
    final harness = _Harness(summaryCompleter: Completer());
    await tester.pumpWidget(harness.app());
    await tester.pump();

    expect(find.text('✨ Sana İlgi Var'), findsNothing);
    expect(find.byType(DecoratedBox), findsWidgets);
  });

  testWidgets('incoming card isolates its load error and supports retry',
      (tester) async {
    final harness = _Harness(summaryFails: true);
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    expect(find.text('İlgiler şu anda yüklenemiyor.'), findsOneWidget);
    expect(find.text('Tekrar dene'), findsOneWidget);
  });

  testWidgets('incoming card uses free and premium CTA labels', (tester) async {
    final free = _Harness(summary: const IncomingInterestSummary(likes: 1));
    await tester.pumpWidget(free.app());
    await tester.pumpAndSettle();
    expect(find.text('İlgileri Gör'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    final premium = _Harness(
        isPremium: true, summary: const IncomingInterestSummary(likes: 1));
    await tester.pumpWidget(premium.app());
    await tester.pumpAndSettle();
    expect(find.text('Seni Beğenenleri Gör'), findsOneWidget);
  });

  test('incoming interest localization supports Turkish and English', () {
    expect(AppLocalizations(const Locale('tr')).discoveryIncomingLikes(1),
        '1 kişi seni beğendi.');
    expect(AppLocalizations(const Locale('en')).discoveryIncomingLikes(2),
        '2 people like you.');
  });

  testWidgets('shows match feedback only when a new match is created',
      (tester) async {
    final harness = _Harness(match: _FakeMatchRepository(createsMatch: true));
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('İlgimi Çekti'));
    await tester.tap(find.text('İlgimi Çekti'));
    await tester.pumpAndSettle();
    expect(find.text('Eşleştiniz! ❤️'), findsOneWidget);
    expect(find.text('Eşleşmelerime Git'), findsOneWidget);
  });

  testWidgets('does not show feedback for pass or blocked match',
      (tester) async {
    final pass = _Harness();
    await tester.pumpWidget(pass.app());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Geç'));
    await tester.tap(find.text('Geç'));
    await tester.pumpAndSettle();
    expect(find.text('Eşleştiniz! ❤️'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    final blocked = _Harness(match: _FakeMatchRepository(blocked: true));
    await tester.pumpWidget(blocked.app());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('İlgimi Çekti'));
    await tester.tap(find.text('İlgimi Çekti'));
    await tester.pumpAndSettle();
    expect(find.text('Eşleştiniz! ❤️'), findsNothing);
  });

  testWidgets('shows match feedback after Special Interest', (tester) async {
    final harness = _Harness(
        isPremium: true, match: _FakeMatchRepository(createsMatch: true));
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await _openReasonSheet(tester);
    await tester.tap(find.text('Kişiliği'));
    await tester.pump();
    await tester.tap(find.text('Özel İlgi Gönder'));
    await tester.pumpAndSettle();
    expect(find.text('Eşleştiniz! ❤️'), findsOneWidget);
  });

  testWidgets('match feedback CTA navigates to matches', (tester) async {
    final harness = _Harness(match: _FakeMatchRepository(createsMatch: true));
    await tester.pumpWidget(harness.routerApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('İlgimi Çekti'));
    await tester.tap(find.text('İlgimi Çekti'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eşleşmelerime Git'));
    await tester.pumpAndSettle();
    expect(find.text('matches destination'), findsOneWidget);
  });

  test('match feedback localization supports Turkish and English', () {
    expect(AppLocalizations(const Locale('tr')).matchFeedbackTitle,
        'Eşleştiniz! ❤️');
    expect(AppLocalizations(const Locale('en')).matchFeedbackTitle,
        'It’s a match! ❤️');
  });
}

Future<void> _openReasonSheet(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Özel İlgi'));
  await tester.tap(find.text('Özel İlgi'));
  await tester.pumpAndSettle();
}

class _Harness {
  factory _Harness(
      {bool isPremium = false,
      bool shouldFail = false,
      Completer<void>? submitCompleter,
      IncomingInterestSummary summary = const IncomingInterestSummary(),
      bool summaryFails = false,
      Completer<IncomingInterestSummary>? summaryCompleter,
      _FakeMatchRepository? match}) {
    final repository = _FakeInterestRepository(
        shouldFail: shouldFail,
        submitCompleter: submitCompleter,
        summary: summary,
        summaryFails: summaryFails,
        summaryCompleter: summaryCompleter);
    return _Harness._(
        isPremium: isPremium,
        repository: repository,
        container: ProviderContainer(overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          discoveryControllerProvider
              .overrideWith(_TestDiscoveryController.new),
          interestRepositoryProvider.overrideWithValue(repository),
          matchRepositoryProvider
              .overrideWithValue(match ?? _FakeMatchRepository()),
          premiumStateProvider.overrideWithValue(isPremium),
        ]));
  }

  _Harness._(
      {required this.isPremium,
      required this.container,
      required this.repository});

  final bool isPremium;
  final ProviderContainer container;
  final _FakeInterestRepository repository;

  Widget app({double textScale = 1}) {
    return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!),
            theme: NoxTheme.dark,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const DiscoveryPage()));
  }

  Widget routerApp() {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const DiscoveryPage()),
      GoRoute(
          path: '/matches',
          builder: (_, __) => const Scaffold(body: Text('matches destination')))
    ]);
    return UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
            theme: NoxTheme.dark,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router));
  }
}

class _TestAuthController extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'current-user', email: 'test@nox.app', emailVerified: true));
}

class _TestDiscoveryController extends DiscoveryController {
  @override
  Future<void> retry() async => state = AsyncData(await build());
  void show(AsyncValue<List<PublicProfile>> value) => state = value;
  @override
  Future<List<PublicProfile>> build() async => const [
        PublicProfile(
            uid: 'profile-1',
            displayName: 'Ada',
            age: 26,
            photoUrls: ['https://example.com/private-photo.jpg'])
      ];
}

class _FakeInterestRepository implements InterestRepository {
  _FakeInterestRepository(
      {this.shouldFail = false,
      this.submitCompleter,
      this.summary = const IncomingInterestSummary(),
      this.summaryFails = false,
      this.summaryCompleter});

  final items = <Interaction>[];
  final bool shouldFail;
  final Completer<void>? submitCompleter;
  final IncomingInterestSummary summary;
  final bool summaryFails;
  final Completer<IncomingInterestSummary>? summaryCompleter;

  @override
  Future<void> submit(Interaction interaction) async {
    items.add(interaction);
    await submitCompleter?.future;
    if (shouldFail) throw const InterestFailure('saveFailed');
  }

  @override
  Future<int> incomingCount(String uid, InteractionType type) async => 0;

  @override
  Future<Set<String>> getOutgoingIds(String uid) async => {};

  @override
  Future<IncomingInterestSummary> incomingSummary(String uid) async {
    if (summaryFails) throw const InterestFailure('loadFailed');
    return summaryCompleter?.future ?? summary;
  }

  @override
  Future<IncomingInteractionPage> getIncomingInteractions(String uid,
          {Object? cursor, int pageSize = 10}) async =>
      const IncomingInteractionPage(items: []);
}

class _FakeMatchRepository implements MatchRepository {
  _FakeMatchRepository({this.createsMatch = false, this.blocked = false});
  final bool createsMatch;
  final bool blocked;

  @override
  Future<NoxMatch?> createMatchIfNeeded(String a, String b) async =>
      createsMatch && !blocked ? NoxMatch(userAUid: a, userBUid: b) : null;

  @override
  Future<NoxMatch?> getMatch(String a, String b) async =>
      blocked ? const NoxMatch(userAUid: 'a', userBUid: 'b') : null;

  @override
  Future<List<NoxMatch>> getMatches(String uid) async => [];
}
