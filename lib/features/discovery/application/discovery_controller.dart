import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/application/auth_controller.dart';
import '../../profile/application/profile_setup_controller.dart';
import '../../profile/domain/user_profile.dart';
import '../data/firestore_discovery_repository.dart';
import '../domain/common_ground.dart';
import '../domain/discovery_repository.dart';
import '../domain/public_profile.dart';
import '../../safety/application/safety_controller.dart';

final discoveryRepositoryProvider =
    Provider<DiscoveryRepository>((ref) => FirestoreDiscoveryRepository());
final discoveryControllerProvider =
    AsyncNotifierProvider<DiscoveryController, List<PublicProfile>>(
        DiscoveryController.new);

/// Category chosen on the interests page; null shows everyone.
final discoveryInterestProvider = StateProvider<String?>((ref) => null);

class DiscoveryController extends AsyncNotifier<List<PublicProfile>> {
  // Filtered pages can be empty while more people follow.
  static const _emptyPageLimit = 4;
  Object? _cursor;
  UserProfile? _mine;
  var _loadingMore = false;

  /// Whether the server has people beyond the loaded ones.
  bool get hasMore => _cursor != null;

  @override
  Future<List<PublicProfile>> build() {
    // A different account must never inherit the previous member's list.
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    return _load();
  }

  Future<List<PublicProfile>> _load() async {
    _cursor = null;
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null) return [];
    final blocked =
        await ref.read(safetyRepositoryProvider).getBlockedUserIds(uid);
    try {
      _mine = await ref.read(profileRepositoryProvider).getProfile(uid);
    } catch (_) {
      // Common ground is a bonus; discovery works without it.
      _mine = null;
    }
    return _nextPage(uid, blocked);
  }

  Future<List<PublicProfile>> _nextPage(String uid, Set<String> blocked) async {
    var profiles = <PublicProfile>[];
    for (var i = 0; i < _emptyPageLimit; i++) {
      final page = await ref
          .read(discoveryRepositoryProvider)
          .getDiscoveryProfiles(currentUid: uid, cursor: _cursor);
      _cursor = page.cursor;
      profiles = page.profiles.where((p) => !blocked.contains(p.uid)).toList();
      if (profiles.isNotEmpty || _cursor == null) break;
    }
    // People with the most in common come first within each page.
    final scored = [
      for (var i = 0; i < profiles.length; i++)
        (score: commonGround(_mine, profiles[i]).length, order: i)
    ]..sort((a, b) => a.score == b.score
        ? a.order.compareTo(b.order)
        : b.score.compareTo(a.score));
    return [for (final entry in scored) profiles[entry.order]];
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }

  void removeProfile(String uid) {
    final profiles = state.valueOrNull;
    if (profiles == null) return;
    state = AsyncData(profiles.where((profile) => profile.uid != uid).toList());
  }

  Future<void> loadMore() async {
    if (_loadingMore || _cursor == null) return;
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null) return;
    _loadingMore = true;
    try {
      final next = await _nextPage(uid, const {});
      if (ref.read(authControllerProvider).user?.id != uid) return;
      state = AsyncData([...state.valueOrNull ?? [], ...next]);
    } finally {
      _loadingMore = false;
    }
  }
}

/// The character of someone met earlier, for places that only know the id.
/// Null while unknown; the emblem then shows the member's stable default.
final memberAvatarProvider = FutureProvider.autoDispose.family<String?, String>(
    (ref, uid) async =>
        (await ref.watch(memberProfileProvider(uid).future))?.avatar);

/// The card any member may see: never a name, bio or photo.
final memberProfileProvider = FutureProvider.autoDispose
    .family<PublicProfile?, String>((ref, uid) async => (await ref
        .read(discoveryRepositoryProvider)
        .getPublicProfilesByIds({uid}))[uid]);
