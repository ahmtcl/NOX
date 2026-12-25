import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/onboarding/application/onboarding_providers.dart';
import 'package:nox/features/onboarding/data/onboarding_completion_store.dart';
import 'package:nox/features/onboarding/presentation/onboarding_page.dart';
import 'package:nox/features/profile/application/profile_setup_controller.dart';
import 'package:nox/features/profile/data/profile_setup_draft_store.dart';
import 'package:nox/features/profile/domain/profile_setup_catalog.dart';
import 'package:nox/features/profile/domain/profile_setup_draft.dart';
import 'package:nox/features/profile/domain/profile_repository.dart';
import 'package:nox/features/profile/domain/user_profile.dart';
import 'package:nox/features/profile/presentation/profile_setup_page.dart';

final l = AppLocalizations(const Locale('tr'));

class _Store implements OnboardingCompletionStore {
  bool completed = false;
  @override
  Future<bool> isCompleted() async => completed;
  @override
  Future<void> markCompleted() async => completed = true;
}

class DraftStore implements ProfileSetupDraftStore {
  ProfileSetupDraft value = ProfileSetupDraft(
      photoInDiscovery: false,
      selections: {
        for (final q in profileQuestions)
          q.question: q.choices.take(q.minimum).map((c) => c.id).toSet(),
      },
      birthDate: DateTime.utc(1995, 6, 15),
      displayName: 'Ada',
      gender: 'woman');
  int clears = 0;
  @override
  Future<ProfileSetupDraft> load() async => value;
  @override
  Future<void> save(ProfileSetupDraft draft) async => value = draft;
  @override
  Future<void> clear() async {
    clears++;
    value = const ProfileSetupDraft();
  }
}

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'a', email: 'a@example.com', emailVerified: true));
}

class _Repository implements ProfileRepository {
  Completer<void>? pending;
  bool fail = false;
  final saved = <ProfileSetupDraft>[];
  @override
  Future<void> createOrUpdateProfile(
      AuthUser user, ProfileSetupDraft draft) async {
    expect(user.id, 'a');
    saved.add(draft);
    if (fail) throw const ProfileFailure('saveFailed');
    if (pending != null) await pending!.future;
  }

  @override
  Future<UserProfile?> getProfile(String uid) async =>
      saved.isNotEmpty && !fail && (pending == null || pending!.isCompleted)
          ? UserProfile(uid: uid)
          : null;
  @override
  Future<void> updateProfile(UserProfile profile) async {}
  @override
  Future<UserPreferences?> getPreferences(String uid) async => null;
  @override
  Future<void> updatePreferences(UserPreferences preferences) async {}
}

Future<GoRouter> _open(WidgetTester tester,
    {bool profile = false,
    DraftStore? draft,
    _Repository? repository,
    _Store? store,
    bool keyboard = false}) async {
  final router = GoRouter(routes: [
    GoRoute(
        path: '/',
        builder: (_, __) =>
            profile ? const ProfileSetupPage() : const OnboardingPage()),
    GoRoute(
        path: '/auth',
        builder: (_, __) => const Scaffold(body: Text('auth destination'))),
    GoRoute(
        path: '/home',
        builder: (_, __) => const Scaffold(body: Text('home destination'))),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
      overrides: [
        onboardingCompletionStoreProvider.overrideWithValue(store ?? _Store()),
        profileSetupDraftStoreProvider.overrideWithValue(draft ?? DraftStore()),
        profileRepositoryProvider
            .overrideWithValue(repository ?? _Repository()),
        authControllerProvider.overrideWith(_Auth.new),
      ],
      child: MaterialApp.router(
        theme: NoxTheme.dark,
        routerConfig: router,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: keyboard
                    ? const TextScaler.linear(2)
                    : TextScaler.noScaling,
                viewInsets: keyboard
                    ? const EdgeInsets.only(bottom: 200)
                    : EdgeInsets.zero),
            child: child!),
      )));
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tap(WidgetTester tester, String text,
    {bool settle = true}) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _summary(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await _tap(tester, l.profileContinue);
  }
}

void main() {
  testWidgets('four slides retain messages, progress, back and completion',
      (tester) async {
    final store = _Store();
    await _open(tester, store: store);
    expect(
        tester
            .widget<PageView>(find.byType(PageView))
            .childrenDelegate
            .estimatedChildCount,
        4);
    for (var i = 0; i < 4; i++) {
      expect(find.text(l.onboardingTitle(i)), findsOneWidget);
      expect(find.text(l.onboardingBody(i)), findsOneWidget);
      expect(find.bySemanticsLabel('${i + 1} / 4'), findsOneWidget);
      if (i == 1) {
        await _tap(tester, l.back);
        expect(find.text(l.onboardingTitle(0)), findsOneWidget);
        await _tap(tester, l.next);
      }
      await _tap(tester, i == 3 ? l.startNox : l.next);
    }
    expect(store.completed, isTrue);
    expect(find.text('auth destination'), findsOneWidget);
  });
  testWidgets('skip persists onboarding completion', (tester) async {
    final store = _Store();
    await _open(tester, store: store);
    await _tap(tester, l.skip);
    expect(store.completed, isTrue);
    expect(find.text('auth destination'), findsOneWidget);
  });
  testWidgets(
      'all ten categories and personal answer survive back navigation and reload',
      (tester) async {
    final draft = DraftStore();
    await _open(tester, profile: true, draft: draft);
    expect(profileQuestions, hasLength(10));
    for (final q in profileQuestions) {
      expect(find.text(l.profileQuestion(q.question.name)), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNWidgets(q.minimum));
      await _tap(tester, l.profileContinue);
    }
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('profileNameField')))
            .controller!
            .text,
        'Ada');
    await _tap(tester, l.profileContinue);
    await tester.enterText(find.byType(TextField), 'Mevcut kişisel yanıt');
    await tester.pumpAndSettle();
    await _tap(tester, l.profileBack);
    await _tap(tester, l.profileContinue);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Mevcut kişisel yanıt');
    await _tap(tester, l.profileContinue);
    expect(find.text('Mevcut kişisel yanıt'), findsOneWidget);
    expect(draft.value.selections, hasLength(10));
    await tester.pumpWidget(const SizedBox());
    await _open(tester, profile: true, draft: draft);
    expect(find.byIcon(Icons.check_circle), findsNWidgets(3));
    for (var i = 0; i < 11; i++) {
      await _tap(tester, l.profileContinue);
    }
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Mevcut kişisel yanıt');
  });
  testWidgets(
      'save sends draft, shows loading, clears draft and navigates on success',
      (tester) async {
    final draft = DraftStore();
    final repository = _Repository()..pending = Completer<void>();
    await _open(tester, profile: true, draft: draft, repository: repository);
    await _summary(tester);
    await _tap(tester, l.profileFinish, settle: false);
    expect(repository.saved, hasLength(1));
    expect(repository.saved.single.selections, draft.value.selections);
    expect(find.text(l.profileSaving), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    expect(draft.clears, 0);
    repository.pending!.complete();
    await tester.pumpAndSettle();
    expect(draft.clears, 1);
    expect(find.text('home destination'), findsOneWidget);
  });
  testWidgets('identity step needs a name and gender before continuing',
      (tester) async {
    final draft = DraftStore();
    draft.value = ProfileSetupDraft(
        selections: draft.value.selections, birthDate: draft.value.birthDate);
    await _open(tester, profile: true, draft: draft);
    for (var i = 0; i < 10; i++) {
      await _tap(tester, l.profileContinue);
    }
    final next = find.widgetWithText(FilledButton, l.profileContinue);
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('profileNameField')), 'Deniz');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tester.ensureVisible(find.text(l.profileGender('woman')).first);
    await tester.tap(find.text(l.profileGender('woman')).first);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    expect(draft.value.displayName, 'Deniz');
    expect(draft.value.gender, 'woman');
  });
  testWidgets('setup asks whether the photo may be seen before it goes on',
      (tester) async {
    final draft = DraftStore();
    final old = draft.value;
    draft.value = ProfileSetupDraft(
        selections: old.selections,
        birthDate: old.birthDate,
        displayName: 'Deniz',
        gender: 'woman');
    await _open(tester, profile: true, draft: draft);
    for (var i = 0; i < 11; i++) {
      await _tap(tester, l.profileContinue);
    }
    final next = find.widgetWithText(FilledButton, l.profileContinue);
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await _tap(tester, l.photoChoice('show'));
    expect(draft.value.photoInDiscovery, isTrue);
    expect(ProfileSetupDraft.fromJson(draft.value.toJson()).photoInDiscovery,
        isTrue);
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
  });
  testWidgets('save failure retains draft and permits successful retry',
      (tester) async {
    final draft = DraftStore();
    final repository = _Repository()..fail = true;
    await _open(tester, profile: true, draft: draft, repository: repository);
    await _summary(tester);
    await _tap(tester, l.profileFinish);
    expect(find.text(l.profileSaveFailed), findsOneWidget);
    expect(draft.clears, 0);
    expect(draft.value.selections, hasLength(10));
    repository.fail = false;
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await _tap(tester, l.profileFinish);
    expect(repository.saved, hasLength(2));
    expect(find.text('home destination'), findsOneWidget);
  });
  for (final profile in [false, true]) {
    testWidgets(
        '${profile ? 'profile' : 'onboarding'} supports small screen and double text scale',
        (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _open(tester, profile: profile, keyboard: profile);
      if (profile) {
        for (var i = 0; i < 11; i++) {
          await _tap(tester, l.profileContinue);
        }
        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), 'Klavye açıkken yanıt');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(l.profileContinue));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text(l.profileContinue)).bottom,
            lessThanOrEqualTo(280));
      } else {
        for (var i = 0; i < 3; i++) {
          await _tap(tester, l.next);
        }
        expect(find.text(l.startNox), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
