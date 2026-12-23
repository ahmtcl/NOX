import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/interest/application/interest_controller.dart';
import 'package:nox/features/interest/data/firestore_interest_repository.dart';
import 'package:nox/features/interest/domain/interaction.dart';
import 'package:nox/features/interest/domain/interest_repository.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/profile/application/profile_setup_controller.dart';
import 'package:nox/features/profile/data/profile_setup_draft_store.dart';
import 'package:nox/features/profile/domain/profile_repository.dart';
import 'package:nox/features/profile/domain/profile_setup_draft.dart';
import 'package:nox/features/profile/domain/user_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

const a = AuthUser(id: 'a', email: 'a@test.invalid', emailVerified: true);
const b = AuthUser(id: 'b', email: 'b@test.invalid', emailVerified: true);

class NoClientReads implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Interaction must not read Firestore client documents');
}

class Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(a);
  void change(AuthState next) => state = next;
}

class Draft implements ProfileSetupDraftStore {
  bool cleared = false;
  @override
  Future<ProfileSetupDraft> load() async => ProfileSetupDraft(
      birthDate: DateTime.utc(1995, 6, 15),
      displayName: 'Ada',
      gender: 'woman');
  @override
  Future<void> save(ProfileSetupDraft value) async {}
  @override
  Future<void> clear() async {
    cleared = true;
  }
}

class Profiles implements ProfileRepository {
  final profiles = <String, UserProfile>{};
  bool fail = false;
  Completer<void>? pending;
  int writes = 0;
  @override
  Future<void> createOrUpdateProfile(
      AuthUser user, ProfileSetupDraft draft) async {
    writes++;
    if (fail) throw const ProfileFailure('networkError');
    if (pending != null) await pending!.future;
    profiles[user.id] = UserProfile(uid: user.id);
  }

  @override
  Future<UserProfile?> getProfile(String uid) async => profiles[uid];
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected profile operation');
}

class Discovery extends DiscoveryController {
  @override
  Future<List<PublicProfile>> build() async => [];
}

ProviderContainer container(Profiles repo, Draft draft) =>
    ProviderContainer(overrides: [
      authControllerProvider.overrideWith(Auth.new),
      profileRepositoryProvider.overrideWithValue(repo),
      profileSetupDraftStoreProvider.overrideWithValue(draft),
      discoveryControllerProvider.overrideWith(Discovery.new),
      incomingInterestSummaryProvider
          .overrideWith((_, __) async => const IncomingInterestSummary()),
    ]);

void main() {
  test('foreign UID cannot initiate profile save', () async {
    final repo = Profiles(), draft = Draft();
    final c = container(repo, draft);
    addTearDown(c.dispose);
    await c.read(profileSetupControllerProvider.future);
    expect(
        await c.read(profileSetupSaveControllerProvider.notifier).complete(b),
        false);
    expect(repo.writes, 0);
    expect(draft.cleared, false);
  });
  test(
      'atomic interaction parses canonical Match without client Firestore reads',
      () async {
    final repo = FirestoreInterestRepository(
        firestore: NoClientReads(),
        invoke: (_) async => {
              'match': {
                'id': 'a_b',
                'userAUid': 'a',
                'userBUid': 'b',
                'status': 'active',
                'createdAt': 1000,
                'updatedAt': 1000
              }
            });
    final c = ProviderContainer(
        overrides: [interestRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    final result = await c
        .read(interestControllerProvider.notifier)
        .sendWithMatch(const Interaction(
            fromUid: 'b', toUid: 'a', type: InteractionType.like));
    expect(result.sent, true);
    expect(result.createdMatch?.matchId, 'a_b');
    expect(result.createdMatch?.createdAt?.millisecondsSinceEpoch, 1000);
  });
  test('unexpected async exception becomes controlled failure', () async {
    final repo = FirestoreInterestRepository(
        firestore: NoClientReads(),
        invoke: (_) async => throw StateError('transport'));
    final c = ProviderContainer(
        overrides: [interestRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    expect(
        (await c.read(interestControllerProvider.notifier).sendWithMatch(
                const Interaction(
                    fromUid: 'a', toUid: 'b', type: InteractionType.like)))
            .sent,
        false);
    expect(c.read(interestControllerProvider).hasError, true);
  });
  testWidgets(
      'real router refreshes cached incomplete profile without restart or redirect loop',
      (t) async {
    SharedPreferences.setMockInitialValues({'onboarding_completed': true});
    final repo = Profiles(), draft = Draft();
    final c = container(repo, draft);
    addTearDown(c.dispose);
    expect(await c.read(profileCompletionProvider.future), false);
    await c.read(profileSetupControllerProvider.future);
    final router = c.read(appRouterProvider);
    router.go('/profile/setup');
    await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router)));
    await t.pumpAndSettle();
    expect(
        await c.read(profileSetupSaveControllerProvider.notifier).complete(a),
        true);
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/home');
    expect(repo.writes, 1);
    expect(draft.cleared, true);
    final auth = c.read(authControllerProvider.notifier) as Auth;
    auth.change(const AuthState.unauthenticated());
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/auth/login');
    auth.change(const AuthState.authenticated(a));
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/home');
    router.dispose();
  });
  test('failed save preserves incomplete state and draft', () async {
    final repo = Profiles()..fail = true, draft = Draft();
    final c = container(repo, draft);
    addTearDown(c.dispose);
    await c.read(profileSetupControllerProvider.future);
    expect(
        await c.read(profileSetupSaveControllerProvider.notifier).complete(a),
        false);
    expect(await c.read(profileCompletionProvider.future), false);
    expect(draft.cleared, false);
    expect(
        c.read(profileSetupSaveControllerProvider).errorCode, 'networkError');
  });
  test(
      'account change during write never completes new account or clears its draft',
      () async {
    final repo = Profiles()..pending = Completer<void>(), draft = Draft();
    final c = container(repo, draft);
    addTearDown(c.dispose);
    await c.read(profileSetupControllerProvider.future);
    final save =
        c.read(profileSetupSaveControllerProvider.notifier).complete(a);
    (c.read(authControllerProvider.notifier) as Auth)
        .change(const AuthState.authenticated(b));
    repo.pending!.complete();
    expect(await save, false);
    expect(await c.read(profileCompletionProvider.future), false);
    expect(draft.cleared, false);
    (c.read(authControllerProvider.notifier) as Auth)
        .change(const AuthState.authenticated(a));
    expect(await c.read(profileCompletionProvider.future), true);
  });
  for (final code in [
    'permission-denied',
    'unavailable',
    'deadline-exceeded'
  ]) {
    test('callable $code is not success and retry remains possible', () async {
      var fail = true, calls = 0;
      final repo = FirestoreInterestRepository(
          firestore: NoClientReads(),
          invoke: (input) async {
            calls++;
            if (fail)
              throw FirebaseFunctionsException(code: code, message: 'test');
            return {'match': null};
          });
      final c = ProviderContainer(
          overrides: [interestRepositoryProvider.overrideWithValue(repo)]);
      addTearDown(c.dispose);
      final controller = c.read(interestControllerProvider.notifier);
      const item =
          Interaction(fromUid: 'a', toUid: 'b', type: InteractionType.like);
      expect((await controller.sendWithMatch(item)).sent, false);
      expect((c.read(interestControllerProvider).error as InterestFailure).code,
          code == 'permission-denied' ? 'accessDenied' : 'networkError');
      fail = false;
      expect((await controller.sendWithMatch(item)).sent, true);
      expect(calls, 2);
    });
  }
  test('malformed callable success is rejected', () async {
    final repo = FirestoreInterestRepository(
        firestore: NoClientReads(),
        invoke: (_) async => {
              'match': {'id': 'x_y'}
            });
    expect(
        repo.submitWithMatch(const Interaction(
            fromUid: 'a', toUid: 'b', type: InteractionType.like)),
        throwsA(isA<InterestFailure>()));
  });
}
