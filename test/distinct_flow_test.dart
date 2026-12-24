import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/core/widgets/nox_talk.dart';
import 'package:nox/features/discovery/application/profile_guesses.dart';
import 'package:nox/features/discovery/domain/member_guess.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/account_repository.dart';
import 'package:nox/features/auth/domain/auth_failure.dart';
import 'package:nox/features/auth/domain/auth_repository.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/auth/presentation/legal_page.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/data/firestore_discovery_repository.dart';
import 'package:nox/features/discovery/data/profile_reveal_api.dart';
import 'package:nox/features/discovery/domain/anonymous_alias.dart';
import 'package:nox/features/discovery/domain/common_ground.dart';
import 'package:nox/features/discovery/domain/discovery_repository.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/match/application/match_controller.dart';
import 'package:nox/features/profile/application/profile_setup_controller.dart';
import 'package:nox/features/profile/domain/profile_setup_catalog.dart';
import 'package:nox/features/profile/domain/user_profile.dart';
import 'package:nox/features/profile/presentation/account_settings_page.dart';
import 'package:nox/features/profile/presentation/discovery_preferences_page.dart';
import 'package:nox/features/safety/application/safety_controller.dart';
import 'package:nox/features/safety/presentation/member_safety_actions.dart';

import 'anonymous_profile_access_test.dart' as access;
import 'hidden_chat_flow_test.dart' as hidden;
import 'onboarding_profile_design_test.dart' as setup;
import 'personal_profile_test.dart' as profile;
import 'three_questions_page_test.dart' as questions;

class _SwitchAuth extends AuthController {
  @override
  AuthState build() => _member('a');
  void change(AuthState next) => state = next;
}

AuthState _member(String id) =>
    AuthState.authenticated(AuthUser(id: id, email: null, emailVerified: true));

class _Discovery implements DiscoveryRepository {
  _Discovery(this.pages);
  final Map<Object?, DiscoveryPage> pages;
  final calls = <(String, Object?)>[];
  @override
  Future<DiscoveryPage> getDiscoveryProfiles(
      {required String currentUid, Object? cursor, int pageSize = 10}) async {
    calls.add((currentUid, cursor));
    return pages[cursor] ?? const DiscoveryPage(profiles: []);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Account implements AccountRepository {
  @override
  bool get usesPassword => true;
  final passwords = <String?>[];
  String? failure;
  @override
  Future<void> deleteAccount({String? password}) async {
    passwords.add(password);
    if (failure != null) throw AuthFailure(failure!);
  }
}

class _Preferences extends profile.Repository {
  final saved = <UserPreferences>[];
  @override
  Future<UserPreferences?> getPreferences(String uid) async => UserPreferences(
      uid: uid,
      preferredGender: 'man',
      preferredAgeRange: const [25, 35],
      discoveryEnabled: true);
  @override
  Future<void> updatePreferences(UserPreferences p) async => saved.add(p);
}

class _AuthRepository implements AuthRepository {
  final changes = StreamController<AuthUser?>.broadcast();
  @override
  Stream<AuthUser?> authStateChanges() => changes.stream;
  @override
  Future<void> sendPasswordResetEmail(String email) async =>
      throw const AuthFailure('networkError');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _pump(
    WidgetTester t, Widget home, List<Override> overrides) async {
  await t.pumpWidget(ProviderScope(
      overrides: overrides,
      child: MaterialApp(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home)));
  await t.pumpAndSettle();
}

void main() {
  test('nicknames are stable, varied and never contain the account id', () {
    expect(anonymousAlias('member-1'), anonymousAlias('member-1'));
    expect(anonymousAlias('member-1'), isNot(contains('member')));
    final names = {for (var i = 0; i < 200; i++) anonymousAlias('member-$i')};
    expect(names.length, greaterThan(100));
    expect(anonymousAlias('member-1', turkish: false),
        isNot(anonymousAlias('member-1')));
  });

  test('common ground compares only answers to the same question', () {
    const mine = UserProfile(
        uid: 'a',
        personalityTraits: ['curious', 'kind'],
        freeTimePreferences: ['book', 'nature']);
    const other = PublicProfile(
        uid: 'b',
        personalityTraits: ['kind', 'bold'],
        freeTimePreferences: ['book'],
        musicPreferences: ['curious']);
    expect(commonGround(mine, other), ['kind', 'book']);
    expect(commonGround(null, other), isEmpty);
  });

  test('every interest category maps to answers that exist in setup', () {
    final known = {
      for (final q in profileQuestions) ...q.choices.map((c) => c.id)
    };
    interestCategories.forEach((category, ids) {
      expect(ids.difference(known), isEmpty, reason: category);
    });
    expect(
        hasInterest(
            const PublicProfile(uid: 'b', freeTimePreferences: ['book']),
            'Kitap'),
        isTrue);
    expect(hasInterest(const PublicProfile(uid: 'b'), 'Kitap'), isFalse);
  });

  test('more than ten matches are all looked up', () async {
    final sizes = <int>[];
    final repo = FirestoreDiscoveryRepository(
        firestore: access.Database(),
        anonymousInvoke: (data) async {
          final ids = data['uids'] as List;
          sizes.add(ids.length);
          return {
            'profiles': [
              for (final id in ids) {'uid': id}
            ],
            'nextCursor': null
          };
        });
    final result = await repo
        .getPublicProfilesByIds({for (var i = 0; i < 23; i++) 'member-$i'});
    expect(result, hasLength(23));
    expect(sizes, [10, 10, 3]);
  });

  test('discovery skips empty pages, ranks by common ground, follows account',
      () async {
    final repo = _Discovery({
      null: const DiscoveryPage(profiles: [], cursor: 'p1'),
      'p1': const DiscoveryPage(profiles: [
        PublicProfile(uid: 'x'),
        PublicProfile(uid: 'y', freeTimePreferences: ['book']),
      ], cursor: 'p2'),
      'p2': const DiscoveryPage(profiles: [PublicProfile(uid: 'z')]),
    });
    final c = ProviderContainer(overrides: [
      authControllerProvider.overrideWith(_SwitchAuth.new),
      discoveryRepositoryProvider.overrideWithValue(repo),
      safetyRepositoryProvider.overrideWithValue(hidden.Safety()),
      profileRepositoryProvider.overrideWithValue(profile.Repository()
        ..profile = const UserProfile(uid: 'a', freeTimePreferences: ['book'])),
    ]);
    addTearDown(c.dispose);
    final first = await c.read(discoveryControllerProvider.future);
    expect(first.map((p) => p.uid), ['y', 'x']);
    final controller = c.read(discoveryControllerProvider.notifier);
    expect(controller.hasMore, isTrue);
    await controller.loadMore();
    expect(c.read(discoveryControllerProvider).requireValue.map((p) => p.uid),
        ['y', 'x', 'z']);
    expect(controller.hasMore, isFalse);
    (c.read(authControllerProvider.notifier) as _SwitchAuth)
        .change(_member('b'));
    await c.read(discoveryControllerProvider.future);
    expect(repo.calls.last.$1, 'b');
  });

  test('reveal state reads own consent only and rejects unknown fields',
      () async {
    final api = CallableProfileRevealApi(
        invoke: (_, __) async => {'requested': true, 'revealed': false});
    final state = await api.state('a_b');
    expect(state.requested, isTrue);
    expect(state.revealed, isFalse);
    final unsafe = CallableProfileRevealApi(
        invoke: (_, __) async =>
            {'requested': false, 'revealed': false, 'otherRequested': true});
    await expectLater(
        unsafe.state('a_b'), throwsA(isA<ProfileRevealFailure>()));
  });

  test('a failed password reset reports the error and stops loading', () async {
    final repo = _AuthRepository();
    final c = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    addTearDown(repo.changes.close);
    c.listen(authControllerProvider, (_, __) {});
    final errors = <String?>[];
    c.listen(authControllerProvider, (_, next) => errors.add(next.errorCode));
    repo.changes.add(null);
    await Future<void>.delayed(Duration.zero);
    await c
        .read(authControllerProvider.notifier)
        .resetPassword('a@example.com');
    expect(errors, contains('networkError'));
    expect(c.read(authControllerProvider).isLoading, isFalse);
  });

  testWidgets('photos need consent that is asked for, not messages', (t) async {
    final f = hidden.Fixture();
    await f.open(t);
    await t.enterText(find.byType(TextField), 'mesaj');
    await hidden.tap(t, 'Gönder');
    expect(find.text('Fotoğraflar yalnızca ikiniz de onaylarsanız açılır.'),
        findsOneWidget);
    await hidden.tap(t, 'Fotoğrafları Aç');
    await hidden.tap(t, 'Vazgeç');
    expect(f.reveals.requests, 0);
    await hidden.tap(t, 'Fotoğrafları Aç');
    await hidden.tap(t, 'Onay Ver');
    expect(f.reveals.requests, 1);
  });

  testWidgets('chat messages keep one calm size', (t) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Column(children: [
      for (final text in ['Selam', 'Bugün nasıl geçti senin için acaba?'])
        NoxMessage(text: text, own: false, tone: NoxTone.tomato)
    ]))));
    for (final text in ['Selam', 'Bugün nasıl geçti senin için acaba?']) {
      expect(t.widget<Text>(find.text(text)).style!.fontSize, 16);
    }
  });

  testWidgets('a match profile opens by guessing and feeds the chat',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    const other = PublicProfile(
        uid: 'b',
        displayName: 'Gizli Ad',
        musicPreferences: ['jazz'],
        travelStyles: ['nature']);
    final f = hidden.Fixture();
    final c = await f.open(t,
        extra: [memberProfileProvider.overrideWith((_, __) async => other)]);
    await t.tap(find.text(anonymousAlias('b')));
    await t.pumpAndSettle();
    final l = AppLocalizations(const Locale('tr'));
    expect(find.text('Gizli Ad'), findsNothing);
    expect(find.text(l.guessProgress(2, 0)), findsOneWidget);
    expect(find.text(l.guessAsk), findsNothing);
    final guess = guessesAbout(other).first;
    final right = find.text(l.profileOption(guess.answer));
    await t.scrollUntilVisible(right, 200,
        scrollable: find.byType(Scrollable).last);
    await t.tap(right);
    await t.pumpAndSettle();
    expect(c.read(profileGuessesProvider((uid: 'a', otherUid: 'b'))).value,
        {guess.question.name: guess.answer});
    await t.ensureVisible(find.text(l.guessAsk));
    await t.tap(find.text(l.guessAsk));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text,
        l.guessTopic(guess.answer));
    expect(f.conversations.writes, 0);
  });

  testWidgets('a suggested question fills the composer without sending',
      (t) async {
    final f = hidden.Fixture();
    await f.open(t);
    await hidden.tap(t, 'Soru öner');
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text,
        isNotEmpty);
    expect(f.conversations.writes, 0);
  });

  testWidgets('ending a match asks first and calls the server once', (t) async {
    final ended = <String>[];
    await _pump(
        t,
        const Scaffold(
            body: MemberSafetyActions(otherUid: 'b', canEndMatch: true)),
        [
          authControllerProvider.overrideWith(() => questions.Auth('a')),
          discoveryRepositoryProvider.overrideWithValue(_Discovery({})),
          safetyRepositoryProvider.overrideWithValue(hidden.Safety()),
          profileRepositoryProvider.overrideWithValue(profile.Repository()),
          endMatchProvider.overrideWithValue((uid) async => ended.add(uid)),
        ]);
    Future<void> openDialog() async {
      await t.tap(find.byType(IconButton));
      await t.pumpAndSettle();
      await t.tap(find.text('Eşleşmeyi bitir'));
      await t.pumpAndSettle();
    }

    await openDialog();
    await t.tap(find.widgetWithText(
        TextButton, AppLocalizations(const Locale('tr')).safetyCancel));
    await t.pumpAndSettle();
    expect(ended, isEmpty);
    await openDialog();
    await t.tap(find.widgetWithText(FilledButton, 'Eşleşmeyi bitir'));
    await t.pumpAndSettle();
    expect(ended, ['b']);
    expect(find.text('Eşleşme bitti.'), findsOneWidget);
  });

  testWidgets('blocking inside a nested tab closes the dialog, then the page',
      (t) async {
    await _pump(
        t,
        Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (context) => Scaffold(
                    body: TextButton(
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                                builder: (_) => const Scaffold(
                                    body: MemberSafetyActions(otherUid: 'b')))),
                        child: const Text('Kişiyi aç'))))),
        [
          authControllerProvider.overrideWith(() => questions.Auth('a')),
          discoveryRepositoryProvider.overrideWithValue(_Discovery({})),
          safetyRepositoryProvider.overrideWithValue(profile.Safety()),
          profileRepositoryProvider.overrideWithValue(profile.Repository()),
        ]);
    final l = AppLocalizations(const Locale('tr'));
    await t.tap(find.text('Kişiyi aç'));
    await t.pumpAndSettle();
    await t.tap(find.byType(IconButton));
    await t.pumpAndSettle();
    await t.tap(find.text(l.discoveryBlock));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, l.discoveryBlock));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Kişiyi aç'), findsOneWidget);
    expect(find.text(l.safetyBlocked), findsOneWidget);
  });

  testWidgets('deleting the account needs the password and shows failures',
      (t) async {
    final account = _Account()..failure = 'wrongPassword';
    final drafts = setup.DraftStore();
    await _pump(t, const AccountSettingsPage(), [
      authControllerProvider.overrideWith(() => questions.Auth('a')),
      accountRepositoryProvider.overrideWithValue(account),
      profileSetupDraftStoreProvider.overrideWithValue(drafts),
    ]);
    await t.scrollUntilVisible(find.text('Hesabımı sil'), 200,
        scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Hesabımı sil'));
    await t.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'Kalıcı olarak sil');
    expect(t.widget<FilledButton>(confirm).onPressed, isNull);
    await t.enterText(find.byKey(const Key('deleteAccountPassword')), 'yanlis');
    await t.pump();
    await t.tap(confirm);
    await t.pumpAndSettle();
    expect(account.passwords, ['yanlis']);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(drafts.clears, 0);
    account.failure = null;
    await t.tap(confirm);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(drafts.clears, 1);
  });

  testWidgets('discovery preferences load and save every choice', (t) async {
    final repo = _Preferences();
    await _pump(t, const DiscoveryPreferencesPage(), [
      authControllerProvider.overrideWith(() => questions.Auth('a')),
      profileRepositoryProvider.overrideWithValue(repo),
      discoveryRepositoryProvider.overrideWithValue(_Discovery({})),
      safetyRepositoryProvider.overrideWithValue(hidden.Safety()),
    ]);
    expect(find.textContaining('25 – 35'), findsOneWidget);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Kaydet'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    final saved = repo.saved.single;
    expect(saved.preferredGender, 'man');
    expect(saved.preferredAgeRange, [25, 35]);
    expect(saved.discoveryEnabled, isFalse);
  });

  for (final isPrivacy in [true, false]) {
    testWidgets('legal page has real text (privacy: $isPrivacy)', (t) async {
      await _pump(t, LegalPage(isPrivacy: isPrivacy), const []);
      expect(
          find.text(
              isPrivacy ? 'Hangi bilgileri saklıyoruz' : 'Kimler kullanabilir'),
          findsOneWidget);
      expect(find.textContaining('hazırlanıyor'), findsNothing);
    });
  }
}
