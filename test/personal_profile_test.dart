import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/domain/anonymous_alias.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/profile/application/profile_photo_controller.dart';
import 'package:nox/features/auth/domain/auth_repository.dart';
import 'package:nox/features/auth/domain/auth_failure.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/profile/application/personal_profile_provider.dart';
import 'package:nox/features/profile/application/profile_setup_controller.dart';
import 'package:nox/features/profile/domain/profile_repository.dart';
import 'package:nox/features/profile/data/birth_date_api.dart';
import 'package:nox/features/profile/domain/profile_setup_draft.dart';
import 'package:nox/features/profile/domain/profile_setup_catalog.dart';
import 'package:nox/features/profile/domain/user_profile.dart';
import 'package:nox/features/profile/presentation/account_settings_page.dart';
import 'package:nox/features/profile/presentation/birth_date_picker.dart';
import 'package:nox/features/profile/presentation/personal_profile_page.dart';
import 'package:nox/features/profile/presentation/profile_edit_page.dart';
import 'package:nox/features/safety/application/safety_controller.dart';
import 'package:nox/features/safety/domain/safety_models.dart';
import 'package:nox/features/safety/domain/safety_repository.dart';

const user = AuthUser(id: 'a', email: 'a@example.com', emailVerified: true);

class LogoutRepository implements AuthRepository {
  final changes = StreamController<AuthUser?>.broadcast();
  final pending = Completer<void>();
  int calls = 0;
  bool fail = false;
  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield user;
    yield* changes.stream;
  }

  @override
  Future<void> signOut() async {
    calls++;
    await pending.future;
    if (fail) throw const AuthFailure('networkError');
    changes.add(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected auth call');
}

class Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(user);
  void change(AuthState value) => state = value;
  int exits = 0;
  @override
  Future<void> signOut() async {
    exits++;
    state = const AuthState.unauthenticated();
  }
}

class Repository implements ProfileRepository {
  UserProfile? profile = const UserProfile(
      uid: 'a',
      displayName: 'Ece',
      city: 'İzmir',
      personalityTraits: ['curious', 'kind', 'bold'],
      personalAnswer: 'Kitaplar',
      photoUrls: ['https://private-token.invalid/photo']);
  bool fail = false, saveFail = false;
  Completer<UserProfile?>? pending;
  Completer<void>? savePending;
  final reads = <String>[];
  final writes = <UserProfile>[];
  @override
  Future<UserProfile?> getProfile(String uid) async {
    reads.add(uid);
    if (fail) throw const ProfileFailure('loadFailed');
    return pending != null ? pending!.future : profile;
  }

  @override
  Future<void> updateProfile(UserProfile value) async {
    if (saveFail) throw const ProfileFailure('saveFailed');
    if (savePending != null) await savePending!.future;
    writes.add(value);
    profile = value;
  }

  @override
  Future<void> createOrUpdateProfile(AuthUser u, ProfileSetupDraft d) async {}
  @override
  Future<UserPreferences?> getPreferences(String uid) async => null;
  @override
  Future<void> updatePreferences(UserPreferences p) async {}
}

class BirthDates implements BirthDateApi {
  BirthDates({this.fails = false});
  final bool fails;
  final declared = <DateTime>[];
  @override
  Future<bool> declareAdult(DateTime birthDate) async {
    if (fails) throw StateError('offline');
    declared.add(birthDate);
    return isAdultBirthDate(birthDate);
  }
}

class Safety implements SafetyRepository {
  final reads = <String>[];
  final unblocked = <String>[];
  bool fail = false;
  Set<String> ids = {'blocked-b'};
  @override
  Future<Set<String>> getBlockedUserIds(String uid) async {
    reads.add(uid);
    if (fail) throw const SafetyFailure('loadFailed');
    return ids;
  }

  @override
  Future<void> blockUser(BlockedUser b) async {}
  @override
  Future<void> unblockUser(BlockedUser b) async {
    unblocked.add('${b.blockerUid}_${b.blockedUid}');
    ids = {...ids}..remove(b.blockedUid);
  }

  @override
  Future<bool> isBlocked(String a, String b) =>
      throw StateError('No reverse queries');
  @override
  Future<void> reportUser(UserReport r, {bool alsoBlock = false}) async {}
}

Future<ProviderContainer> open(WidgetTester t,
    {Repository? repo,
    Safety? safety,
    String path = '/profile',
    bool small = false,
    bool realRouter = false,
    List<Override> extra = const [],
    LogoutRepository? realAuth}) async {
  if (small) {
    t.view.physicalSize = const Size(320, 480);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }
  late ProviderContainer container;
  await t.pumpWidget(ProviderScope(
      overrides: [
        if (realAuth == null)
          authControllerProvider.overrideWith(Auth.new)
        else
          authRepositoryProvider.overrideWithValue(realAuth),
        profileRepositoryProvider.overrideWithValue(repo ?? Repository()),
        safetyRepositoryProvider.overrideWithValue(safety ?? Safety()),
        profileCompletionProvider.overrideWith((_) async => true),
        ...extra,
      ],
      child: Consumer(builder: (context, ref, _) {
        final router = realRouter
            ? ref.watch(appRouterProvider)
            : GoRouter(initialLocation: path, routes: [
                GoRoute(
                    path: '/profile',
                    builder: (_, __) => const PersonalProfilePage()),
                GoRoute(
                    path: '/profile/edit',
                    builder: (_, __) => const ProfileEditPage()),
                GoRoute(
                    path: '/settings',
                    builder: (_, __) => const AccountSettingsPage()),
                GoRoute(
                    path: '/settings/privacy',
                    builder: (_, __) => const PrivacySettingsPage()),
              ]);
        if (!realRouter) addTearDown(router.dispose);
        return MaterialApp.router(
            theme: NoxTheme.dark,
            routerConfig: router,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(small ? 2 : 1)),
                child: child!));
      })));
  container = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  await t.pump();
  await t.pump();
  if (realRouter) {
    container.read(appRouterProvider).go(path);
    await t.pump();
  }
  await t.pump(const Duration(milliseconds: 100));
  return container;
}

/// Long settings lists build their last rows only when scrolled to.
Future<void> reach(WidgetTester t, String text) async {
  if (find.text(text).evaluate().isEmpty) {
    await t.scrollUntilVisible(find.text(text), 200,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
  }
}

Future<void> tap(WidgetTester t, String text) async {
  await reach(t, text);
  await t.ensureVisible(find.text(text));
  await t.pumpAndSettle();
  await t.ensureVisible(find.text(text));
  await t.pumpAndSettle();
  await t.tap(find.text(text));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('profile edit chips stay readable and retain five-choice maximum',
      (t) async {
    final repo = Repository();
    await open(t, path: '/profile/edit', repo: repo);
    await t.pumpAndSettle();
    final chips = t.widgetList<FilterChip>(find.byType(FilterChip));
    for (final chip in chips) {
      expect(chip.labelStyle!.color,
          chip.selected ? NoxPalette.ground : NoxPalette.text);
    }
    for (final choice in profileQuestions.first.choices) {
      final finder = find.widgetWithText(FilterChip,
          AppLocalizations(const Locale('tr')).profileOption(choice.id));
      if (!t.widget<FilterChip>(finder).selected) {
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pump();
      }
    }
    await tap(t, 'Kaydet');
    expect(repo.writes.single.personalityTraits, hasLength(5));
  });
  testWidgets('profile and settings icons keep contrast on the night ground',
      (t) async {
    await open(t);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Ayarlar'));
    await t.pumpAndSettle();
    expect(t.widget<Icon>(find.byIcon(Icons.edit_outlined)).color,
        NoxPalette.text);
    expect(t.widget<Icon>(find.byIcon(Icons.shield_outlined)).color,
        NoxPalette.text);
    double contrast(Color a, Color b) {
      final light = [a.computeLuminance(), b.computeLuminance()]..sort();
      return (light[1] + .05) / (light[0] + .05);
    }

    for (final surface in [
      NoxPalette.ground,
      NoxPalette.card,
      NoxPalette.raised
    ]) {
      for (final ink in [
        NoxPalette.text,
        NoxPalette.muted,
        NoxPalette.lime,
        NoxPalette.danger
      ]) {
        expect(contrast(ink, surface), greaterThanOrEqualTo(4.5));
      }
    }
    for (final tone in NoxTone.all) {
      expect(contrast(tone.ink, tone.slab), greaterThanOrEqualTo(4.5));
      expect(
          contrast(tone.mine.ink, tone.mine.slab), greaterThanOrEqualTo(4.5));
      // The last line is set far larger than body text.
      expect(contrast(tone.punch, tone.slab), greaterThanOrEqualTo(3));
      expect(tone.mine.slab, isNot(tone.slab));
    }
  });
  setUp(() =>
      SharedPreferences.setMockInitialValues({'onboarding_completed': true}));
  testWidgets('own profile shows own photos and all answers on a short page',
      (t) async {
    final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=');
    final repo = Repository();
    await open(t,
        repo: repo,
        extra: [ownPhotoProvider.overrideWith((_, __) async => png)]);
    await t.pumpAndSettle();
    expect(repo.reads, ['a']);
    expect(find.text('Ece'), findsOneWidget);
    // Once in the large card and once in the row that manages photos.
    expect(find.byType(Image), findsNWidgets(2));
    // Nothing written yet: the page invites the member to write.
    expect(find.text('Sözünü Yaz'), findsOneWidget);
    final position =
        t.state<ScrollableState>(find.byType(Scrollable).first).position;
    final length = position.maxScrollExtent;
    expect(length, lessThan(2 * position.viewportDimension));
    // The end is fixed: scrolling far neither moves it nor passes it.
    await t.drag(find.byType(Scrollable).first, const Offset(0, -9000));
    await t.pumpAndSettle();
    expect(position.pixels, length);
    expect(position.maxScrollExtent, length);
    // Unanswered questions stay out of the short version.
    expect(find.text('Kitaplar'), findsOneWidget);
    expect(find.text('Yanıt verilmedi'), findsNothing);
    await tap(t, 'Tümünü Göster');
    expect(find.text('Yanıt verilmedi'), findsNWidgets(9));
    await tap(t, 'Daha Az Göster');
    expect(find.text('Yanıt verilmedi'), findsNothing);
  });
  testWidgets(
      'profile edits save through current repository and refresh profile',
      (t) async {
    final repo = Repository();
    await open(t, repo: repo);
    await t.pumpAndSettle();
    await tap(t, 'Profilini Düzenle');
    await t.enterText(find.byKey(const Key('profileSentenceField')),
        ' Kaybolmak en iyi plan. ');
    await t.ensureVisible(find.byKey(const ValueKey('avatar-manCap')));
    await t.tap(find.byKey(const ValueKey('avatar-manCap')));
    await t.enterText(find.byType(TextFormField).at(1), 'Yeni ad');
    await t.enterText(find.byType(TextFormField).last, 'Yeni kişisel yanıt');
    await tap(t, 'Kaydet');
    expect(repo.writes.single.uid, 'a');
    expect(repo.writes.single.displayName, 'Yeni ad');
    expect(repo.writes.single.sentence, 'Kaybolmak en iyi plan.');
    expect(repo.writes.single.avatar, 'manCap');
    expect(repo.writes.single.personalAnswer, 'Yeni kişisel yanıt');
    expect(repo.writes.single.photoUrls, repo.profile!.photoUrls);
    expect(repo.writes.single.personalityTraits, ['bold', 'curious', 'kind']);
    expect(find.text('Yeni ad'), findsOneWidget);
  });
  testWidgets('a sentence with contact details is not saved', (t) async {
    final repo = Repository();
    await open(t, path: '/profile/edit', repo: repo);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('profileSentenceField')),
        'Beni ara: 0532 111 22 33');
    await tap(t, 'Kaydet');
    expect(repo.writes, isEmpty);
    expect(
        find.text(AppLocalizations(const Locale('tr')).sentenceContact,
            skipOffstage: false),
        findsOneWidget);
  });
  testWidgets('member without a birth date can add one from the editor',
      (t) async {
    final repo = Repository(), dates = BirthDates();
    await open(t, path: '/profile/edit', repo: repo, extra: [
      birthDateApiProvider.overrideWithValue(dates),
    ]);
    await t.pumpAndSettle();
    final button = find.byKey(const Key('profileBirthDateButton'));
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
    // Nothing in the question gives away which answer is needed.
    final picker = t.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(picker.initialDate, isNull);
    expect(isAdultBirthDate(picker.lastDate), isFalse);
    final year = '${DateTime.now().toUtc().year - 30}';
    await t.scrollUntilVisible(find.text(year), -200,
        scrollable: find.descendant(
            of: find.byType(YearPicker), matching: find.byType(Scrollable)));
    await t.tap(find.text(year));
    await t.pumpAndSettle();
    await t.tap(find.text('10'));
    await t.tap(find.text('Tamam'));
    await t.pumpAndSettle();
    expect(find.textContaining('Doğum tarihin'), findsWidgets);
    await t.tap(find.text('Evet, doğru'));
    await t.pumpAndSettle();
    await tap(t, 'Kaydet');
    expect(isAdultBirthDate(repo.writes.single.birthDate), isTrue);
    expect(repo.writes.single.age, anyOf(29, 30));
  });
  testWidgets('only a confirmed adult birth date is taken over', (t) async {
    final now = DateTime.now().toUtc();
    for (final (years, answer, fails, told, taken) in [
      (30, 'Düzelt', false, 0, false),
      (30, 'Evet, doğru', true, 0, false),
      (10, 'Evet, doğru', false, 1, false),
      (30, 'Evet, doğru', false, 1, true),
    ]) {
      final dates = BirthDates(fails: fails);
      DateTime? result;
      await t.pumpWidget(ProviderScope(
          key: UniqueKey(),
          overrides: [birthDateApiProvider.overrideWithValue(dates)],
          child: MaterialApp(
              locale: const Locale('tr'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                  body: Consumer(
                      builder: (context, ref, _) => TextButton(
                          onPressed: () async => result = await askBirthDate(
                              context, ref, DateTime.utc(now.year - years)),
                          child: const Text('sor')))))));
      await t.pumpAndSettle();
      await t.tap(find.text('sor'));
      await t.pumpAndSettle();
      await t.tap(find.text('Tamam'));
      await t.pumpAndSettle();
      expect(find.textContaining('18'), findsNothing);
      await t.tap(find.text(answer));
      await t.pumpAndSettle();
      expect((dates.declared.length, result != null), (told, taken));
      expect(find.byType(SnackBar), fails ? findsOneWidget : findsNothing);
    }
  });
  testWidgets('a recorded birth date is not editable', (t) async {
    final repo = Repository()
      ..profile = UserProfile(
          uid: 'a', displayName: 'Ece', birthDate: DateTime.utc(1995, 6, 15));
    await open(t, path: '/profile/edit', repo: repo);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('profileBirthDateButton')), findsNothing);
    await tap(t, 'Kaydet');
    expect(repo.writes.single.birthDate, DateTime.utc(1995, 6, 15));
  });
  testWidgets('answered category retains minimum validation', (t) async {
    final repo = Repository();
    await open(t, path: '/profile/edit', repo: repo);
    await t.pumpAndSettle();
    final selected =
        find.byWidgetPredicate((w) => w is FilterChip && w.selected);
    await t.ensureVisible(selected.first);
    await t.pumpAndSettle();
    await t.tap(selected.first);
    await t.pump();
    await tap(t, 'Kaydet');
    expect(repo.writes, isEmpty);
    expect(find.text(AppLocalizations(const Locale('tr')).selectionHint(3, 5)),
        findsOneWidget);
    expect(find.byType(ProfileEditPage), findsOneWidget);
  });
  testWidgets('save failure retains editor and retry succeeds', (t) async {
    final repo = Repository()..saveFail = true;
    await open(t, repo: repo);
    await t.pumpAndSettle();
    await tap(t, 'Profilini Düzenle');
    await tap(t, 'Kaydet');
    expect(find.text('Profil kaydedilemedi. Tekrar deneyebilirsin.'),
        findsOneWidget);
    repo.saveFail = false;
    await tap(t, 'Kaydet');
    expect(repo.writes, hasLength(1));
  });
  testWidgets('load error retry and empty profile work', (t) async {
    final repo = Repository()..fail = true;
    await open(t, repo: repo);
    await t.pumpAndSettle();
    expect(find.text('Profil yüklenemedi.'), findsOneWidget);
    repo.fail = false;
    repo.profile = null;
    await tap(t, 'Tekrar dene');
    expect(find.text('Henüz profil bilgisi yok.'), findsOneWidget);
  });
  testWidgets('loading hides data and foreign profile is rejected', (t) async {
    final repo = Repository()..pending = Completer<UserProfile?>();
    await open(t, repo: repo);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repo.pending!.complete(const UserProfile(uid: 'b', displayName: 'Secret'));
    await t.pumpAndSettle();
    expect(find.text('Secret'), findsNothing);
    expect(find.text('Profil yüklenemedi.'), findsOneWidget);
  });
  testWidgets('account switch hides old profile while new request loads',
      (t) async {
    final repo = Repository();
    final c = await open(t, repo: repo);
    await t.pumpAndSettle();
    repo.pending = Completer<UserProfile?>();
    (c.read(authControllerProvider.notifier) as Auth).change(
        const AuthState.authenticated(
            AuthUser(id: 'b', email: 'b@example.com', emailVerified: true)));
    await t.pump();
    await t.pump();
    expect(find.text('Ece'), findsNothing);
    repo.pending!.complete(const UserProfile(uid: 'b', displayName: 'Deniz'));
    await t.pumpAndSettle();
    expect(repo.reads, ['a', 'b']);
    expect(find.text('Deniz'), findsOneWidget);
  });
  testWidgets('settings exposes persisted actions only and uses auth logout',
      (t) async {
    final c = await open(t, path: '/settings');
    await t.pumpAndSettle();
    expect(find.text('a@example.com'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Hesabı sil'), findsNothing);
    await tap(t, 'Çıkış yap');
    expect((c.read(authControllerProvider.notifier) as Auth).exits, 1);
    expect(find.text('a@example.com'), findsNothing);
  });
  testWidgets('privacy lists only own blocks, supports errors and retry',
      (t) async {
    final safety = Safety()..fail = true;
    await open(t, path: '/settings/privacy', safety: safety);
    await t.pumpAndSettle();
    expect(safety.reads, ['a']);
    safety.fail = false;
    await tap(t, 'Tekrar dene');
    expect(find.text('blocked-b'), findsNothing);
    expect(find.text(anonymousAlias('blocked-b')), findsOneWidget);
    await tap(t, 'Engeli kaldır');
    expect(safety.unblocked, ['a_blocked-b']);
    expect(find.text(anonymousAlias('blocked-b')), findsNothing);
    expect(find.text('Engel kaldırıldı.'), findsOneWidget);
  });
  testWidgets(
      'save loading disables repeated writes and preserves birth date and age',
      (t) async {
    final repo = Repository()
      ..profile = UserProfile(
          uid: 'a',
          displayName: 'Ece',
          age: 29,
          birthDate: DateTime.utc(1997, 5, 2),
          photoUrls: ['gs://private/photo'])
      ..savePending = Completer<void>();
    await open(t, repo: repo);
    await t.pumpAndSettle();
    await tap(t, 'Profilini Düzenle');
    await t.ensureVisible(find.text('Kaydet'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Kaydet'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pump();
    expect(find.text('Kaydediliyor…'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    repo.savePending!.complete();
    await t.pumpAndSettle();
    expect(repo.writes, hasLength(1));
    expect(repo.writes.single.age, 29);
    expect(repo.writes.single.birthDate, DateTime.utc(1997, 5, 2));
    expect(repo.writes.single.photoUrls, ['gs://private/photo']);
  });
  testWidgets(
      'old account request finishing late cannot replace new account profile',
      (t) async {
    final old = Completer<UserProfile?>();
    final next = Completer<UserProfile?>();
    final repo = Repository()..pending = old;
    final c = await open(t, repo: repo);
    repo.pending = next;
    (c.read(authControllerProvider.notifier) as Auth).change(
        const AuthState.authenticated(
            AuthUser(id: 'b', email: 'b@example.com', emailVerified: true)));
    await t.pump();
    await t.pump();
    next.complete(const UserProfile(uid: 'b', displayName: 'Deniz'));
    await t.pumpAndSettle();
    old.complete(const UserProfile(uid: 'a', displayName: 'Old secret'));
    await t.pumpAndSettle();
    expect(find.text('Deniz'), findsOneWidget);
    expect(find.text('Old secret'), findsNothing);
  });
  testWidgets(
      'empty blocks, auth loading and auth errors do not expose account data',
      (t) async {
    final safety = Safety()..ids = {};
    final c = await open(t, path: '/settings/privacy', safety: safety);
    await t.pumpAndSettle();
    expect(find.text('Engellenen kullanıcı yok.'), findsOneWidget);
    final auth = c.read(authControllerProvider.notifier) as Auth;
    auth.change(const AuthState.loading());
    await t.pump();
    expect(find.text('Engellenen kullanıcı yok.'), findsNothing);
    await t.pump();
    expect(await c.read(personalBlocksProvider.future), isEmpty);
    await t.pumpWidget(const SizedBox());
    final settings = await open(t, path: '/settings');
    await t.pumpAndSettle();
    (settings.read(authControllerProvider.notifier) as Auth)
        .change(const AuthState.error('networkError'));
    await t.pumpAndSettle();
    expect(find.text('a@example.com'), findsNothing);
    expect(find.text('Hesap işlemi tamamlanamadı. Yeniden giriş yapabilirsin.'),
        findsOneWidget);
  });
  testWidgets('keyboard and double text scale keep save CTA accessible',
      (t) async {
    await open(t, path: '/profile/edit', small: true);
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 200);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Kaydet'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('Kaydet')).bottom, lessThanOrEqualTo(280));
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'settings logout runs real controller and repository with loading and route protection',
      (t) async {
    final auth = LogoutRepository();
    addTearDown(auth.changes.close);
    final c =
        await open(t, path: '/settings', realRouter: true, realAuth: auth);
    await t.pumpAndSettle();
    await reach(t, 'Çıkış yap');
    await t.ensureVisible(find.text('Çıkış yap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Çıkış yap'));
    await t.pump();
    expect(auth.calls, 1);
    expect(c.read(authControllerProvider).isLoading, isTrue);
    expect(find.text('a@example.com'), findsNothing);
    expect(find.text('Çıkış yap'), findsNothing);
    auth.pending.complete();
    await t.pumpAndSettle();
    expect(c.read(authControllerProvider).status, AuthStatus.unauthenticated);
    expect(c.read(appRouterProvider).routeInformationProvider.value.uri.path,
        '/auth/login');
  });
  testWidgets('real logout failure is reported and keeps the member signed in',
      (t) async {
    final auth = LogoutRepository()..fail = true;
    addTearDown(auth.changes.close);
    final c = await open(t, path: '/settings', realAuth: auth);
    await t.pumpAndSettle();
    await reach(t, 'Çıkış yap');
    await t.ensureVisible(find.text('Çıkış yap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Çıkış yap'));
    await t.pump();
    auth.pending.complete();
    await t.pumpAndSettle();
    // Firebase still holds the session, so the member stays signed in and is
    // told that signing out failed.
    expect(c.read(authControllerProvider).status, AuthStatus.authenticated);
    expect(
        find.text(
            AppLocalizations(const Locale('tr')).authError('networkError')),
        findsOneWidget);
  });
  for (final path in [
    '/profile',
    '/profile/edit',
    '/settings',
    '/settings/privacy'
  ]) {
    testWidgets('$path handles small screen and large text', (t) async {
      await open(t, path: path, small: true);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      if (path == '/profile/edit') {
        await t.ensureVisible(find.text('Kaydet'));
        await t.pumpAndSettle();
        await t.ensureVisible(find.text('Kaydet'));
        await t.pumpAndSettle();
        expect(t.getRect(find.text('Kaydet')).bottom, lessThanOrEqualTo(480));
        expect(t.takeException(), isNull);
      }
    });
    testWidgets('$path rejects protected access after logout', (t) async {
      final c = await open(t, path: path, realRouter: true);
      await t.pumpAndSettle();
      await c.read(authControllerProvider.notifier).signOut();
      await t.pumpAndSettle();
      expect(c.read(appRouterProvider).routeInformationProvider.value.uri.path,
          '/auth/login');
      c.read(appRouterProvider).go(path);
      await t.pumpAndSettle();
      expect(c.read(appRouterProvider).routeInformationProvider.value.uri.path,
          '/auth/login');
    });
  }
}
