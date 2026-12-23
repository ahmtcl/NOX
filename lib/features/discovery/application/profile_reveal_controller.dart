import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/profile_reveal_api.dart';
import '../domain/discovery_session.dart';
import 'three_questions_controller.dart';

final profileRevealApiProvider =
    Provider<ProfileRevealApi>((ref) => CallableProfileRevealApi());
final revealSessionProvider = StreamProvider.autoDispose
    .family<DiscoverySession?, ThreeQuestionsKey>((ref, key) {
  validateRevealKey(key);
  return ref
      .watch(discoverySessionRepositoryProvider)
      .watchSession(key.userAUid, key.userBUid);
});
void validateRevealKey(ThreeQuestionsKey key) {
  if (key.userUid.isEmpty ||
      ![key.userAUid, key.userBUid].contains(key.userUid) ||
      key.sessionId != DiscoverySession.idFor(key.userAUid, key.userBUid))
    throw const ProfileRevealFailure('accessDenied');
}

final profileRevealProvider = AsyncNotifierProvider.autoDispose
    .family<ProfileRevealController, ProfileRevealState, ThreeQuestionsKey>(
        ProfileRevealController.new);

class ProfileRevealController extends AutoDisposeFamilyAsyncNotifier<
    ProfileRevealState, ThreeQuestionsKey> {
  late ThreeQuestionsKey _key;
  bool _busy = false, _disposed = false;
  @override
  Future<ProfileRevealState> build(ThreeQuestionsKey key) {
    _disposed = false;
    _key = key;
    validateRevealKey(key);
    ref.onDispose(() => _disposed = true);
    return ref.watch(profileRevealApiProvider).state(key.sessionId);
  }

  /// Updates the message progress quietly after new messages.
  Future<void> refreshProgress() async {
    if (_busy || !state.hasValue || state.requireValue.canRequest) return;
    try {
      final next =
          await ref.read(profileRevealApiProvider).state(_key.sessionId);
      if (!_disposed && !_busy && state.hasValue) state = AsyncData(next);
    } catch (_) {
      // Keep the last known progress; the next message tries again.
    }
  }

  Future<void> request() async {
    if (_busy ||
        !state.hasValue ||
        state.requireValue.requested ||
        !state.requireValue.canRequest) return;
    _busy = true;
    state = const AsyncLoading();
    try {
      final result =
          await ref.read(profileRevealApiProvider).request(_key.sessionId);
      if (!_disposed) state = AsyncData(result);
    } catch (e, stack) {
      if (!_disposed) state = AsyncError(e, stack);
    } finally {
      _busy = false;
    }
  }
}

final revealedProfileProvider = FutureProvider.autoDispose
    .family<RevealedProfile, ThreeQuestionsKey>((ref, key) async {
  validateRevealKey(key);
  final session = await ref
      .watch(discoverySessionRepositoryProvider)
      .getSession(key.userAUid, key.userBUid);
  if (session?.status != DiscoverySessionStatus.revealed)
    throw const ProfileRevealFailure('accessDenied');
  final profile =
      await ref.watch(profileRevealApiProvider).profile(key.sessionId);
  final other = key.userUid == key.userAUid ? key.userBUid : key.userAUid;
  if (profile.profile.uid != other)
    throw const ProfileRevealFailure('accessDenied');
  return profile;
});
String photoRevealLocation(ThreeQuestionsKey key) => Uri(
    path: '/discovery/sessions/${key.sessionId}/reveal',
    queryParameters: {'userA': key.userAUid, 'userB': key.userBUid}).toString();
