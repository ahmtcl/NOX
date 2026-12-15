import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/profile_reveal_controller.dart';
import 'package:nox/features/discovery/data/profile_reveal_api.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/match/presentation/match_identity.dart';

void main() {
  final key = matchIdentityKey('b', 'a', 'a');
  for (final status in [
    DiscoverySessionStatus.questions,
    DiscoverySessionStatus.hiddenChat,
    DiscoverySessionStatus.closed
  ]) {
    test('no identity API calls for $status', () async {
      final api = _Api();
      final container = ProviderContainer(overrides: [
        authControllerProvider.overrideWith(_Auth.new),
        profileRevealApiProvider.overrideWithValue(api),
        revealSessionProvider
            .overrideWith((ref, key) => Stream.value(_session(status))),
      ]);
      addTearDown(container.dispose);
      final sub = container.listen(matchIdentityProvider(key), (_, __) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      expect(await container.read(matchIdentityProvider(key).future), isNull);
      expect(api.stateCalls, 0);
      expect(api.profileCalls, 0);
    });
  }

  test('mutual reveal loads API identity, closure and stream errors revoke it',
      () async {
    final api = _Api();
    final stream = StreamController<DiscoverySession?>.broadcast();
    final container = ProviderContainer(overrides: [
      authControllerProvider.overrideWith(_Auth.new),
      profileRevealApiProvider.overrideWithValue(api),
      revealSessionProvider.overrideWith((ref, key) => stream.stream),
    ]);
    addTearDown(container.dispose);
    addTearDown(stream.close);
    final sub = container.listen(matchIdentityProvider(key), (_, __) {});
    addTearDown(sub.close);
    await Future<void>.delayed(Duration.zero);
    stream.add(_session(DiscoverySessionStatus.revealed));
    await Future<void>.delayed(Duration.zero);
    expect(
        (await container.read(matchIdentityProvider(key).future))
            ?.profile
            .displayName,
        'Authorized');
    expect(api.profileCalls, 1);
    stream.add(_session(DiscoverySessionStatus.closed));
    await Future<void>.delayed(Duration.zero);
    expect(await container.read(matchIdentityProvider(key).future), isNull);
    stream.add(_session(DiscoverySessionStatus.revealed));
    await Future<void>.delayed(Duration.zero);
    expect(await container.read(matchIdentityProvider(key).future), isNotNull);
    stream.addError(const ProfileRevealFailure('accessDenied'));
    await Future<void>.delayed(Duration.zero);
    expect(await container.read(matchIdentityProvider(key).future), isNull);
  });

  for (final denied in [false, true]) {
    test(
        'revealed projection cannot bypass ${denied ? 'API permission failure' : 'missing server consent'}',
        () async {
      final api = _Api()
        ..denied = denied
        ..revealed = false;
      final container = ProviderContainer(overrides: [
        authControllerProvider.overrideWith(_Auth.new),
        profileRevealApiProvider.overrideWithValue(api),
        revealSessionProvider.overrideWith((ref, key) =>
            Stream.value(_session(DiscoverySessionStatus.revealed))),
      ]);
      addTearDown(container.dispose);
      final sub = container.listen(matchIdentityProvider(key), (_, __) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      final future = container.read(matchIdentityProvider(key).future);
      if (denied) {
        await expectLater(future, throwsA(isA<ProfileRevealFailure>()));
      } else {
        expect(await future, isNull);
      }
      expect(api.profileCalls, 0);
    });
  }

  test('a forged route actor cannot load identity', () async {
    final api = _Api();
    final container = ProviderContainer(overrides: [
      authControllerProvider.overrideWith(_Auth.new),
      profileRevealApiProvider.overrideWithValue(api),
      revealSessionProvider.overrideWith((ref, key) =>
          Stream.value(_session(DiscoverySessionStatus.revealed))),
    ]);
    addTearDown(container.dispose);
    expect(
        await container.read(
            matchIdentityProvider(matchIdentityKey('a', 'b', 'b')).future),
        isNull);
    expect(api.stateCalls, 0);
  });
}

DiscoverySession _session(DiscoverySessionStatus status) => DiscoverySession(
    id: 'a_b',
    userAUid: 'a',
    userBUid: 'b',
    status: status,
    questionIds: const ['q1', 'q2', 'q3'],
    currentQuestionIndex: 2,
    userAWantsReveal: status == DiscoverySessionStatus.revealed,
    userBWantsReveal: status == DiscoverySessionStatus.revealed,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026));

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'a', email: null, emailVerified: true));
}

class _Api implements ProfileRevealApi {
  int stateCalls = 0, profileCalls = 0;
  bool denied = false, revealed = true;
  @override
  Future<ProfileRevealState> state(String id) async {
    stateCalls++;
    if (denied) throw const ProfileRevealFailure('accessDenied');
    return ProfileRevealState(requested: revealed, revealed: revealed);
  }

  @override
  Future<RevealedProfile> profile(String id) async {
    profileCalls++;
    return const RevealedProfile(
        PublicProfile(uid: 'b', displayName: 'Authorized'), []);
  }

  @override
  Future<ProfileRevealState> request(String id) =>
      throw StateError('Must not request reveal');
}
