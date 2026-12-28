import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/application/auth_controller.dart';
import '../../profile/application/personal_profile_provider.dart';
import '../../profile/application/profile_setup_controller.dart';
import '../../profile/domain/user_profile.dart';
import '../data/firestore_discovery_repository.dart';
import '../domain/anonymous_alias.dart';
import '../domain/common_ground.dart';
import '../domain/discovery_filter.dart';
import '../domain/discovery_repository.dart';
import '../domain/public_profile.dart';
import '../../safety/application/safety_controller.dart';
import '../../visibility/application/presence_controller.dart';
import 'discovery_filter_controller.dart';

final discoveryRepositoryProvider =
    Provider<DiscoveryRepository>((ref) => FirestoreDiscoveryRepository());
final discoveryControllerProvider =
    AsyncNotifierProvider<DiscoveryController, List<PublicProfile>>(
        DiscoveryController.new);

/// The person passed last, kept until the next answer so a pass can be undone.
final lastPassedProvider = StateProvider<PublicProfile?>((ref) {
  ref.watch(authControllerProvider.select((auth) => auth.user?.id));
  return null;
});

class DiscoveryController extends AsyncNotifier<List<PublicProfile>> {
  // Filtered pages can be empty while more people follow.
  static const _emptyPageLimit = 4;
  Object? _cursor;
  UserProfile? _mine;
  DiscoveryFilter _filter = const DiscoveryFilter();
  var _loadingMore = false;

  /// Whether the server has people beyond the loaded ones.
  bool get hasMore => _cursor != null;

  @override
  Future<List<PublicProfile>> build() async {
    // A different account must never inherit the previous member's list.
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    // A new filter starts a new list.
    final filter = ref.watch(discoveryFilterProvider.future);
    // Who is not to be found does not look around either.
    final closed = ref.watch(deckClosedProvider) != null;
    _filter = await filter;
    if (closed) {
      _cursor = null;
      return [];
    }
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
          .getDiscoveryProfiles(
              currentUid: uid, cursor: _cursor, filter: _filter);
      _cursor = page.cursor;
      profiles = page.profiles.where((p) => !blocked.contains(p.uid)).toList();
      if (profiles.isNotEmpty || _cursor == null) break;
    }
    // Boosted people lead; then those with the most in common.
    final scored = [
      for (var i = 0; i < profiles.length; i++)
        (
          score: commonGround(_mine, profiles[i]).length +
              (profiles[i].boosted ? 1000 : 0),
          order: i
        )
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

  /// Puts someone back on top; their next answer replaces the earlier one.
  void restoreProfile(PublicProfile profile) => state = AsyncData([
        profile,
        ...?state.valueOrNull?.where((other) => other.uid != profile.uid)
      ]);

  Future<void> loadMore() async {
    if (_loadingMore || _cursor == null) return;
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null) return;
    _loadingMore = true;
    try {
      final next = await _nextPage(uid, const {});
      if (ref.read(authControllerProvider).user?.id != uid) return;
      final shown = state.valueOrNull ?? [];
      final known = {for (final person in shown) person.uid};
      // Someone boosted on the first page comes round again in their place.
      state = AsyncData(
          [...shown, ...next.where((person) => known.add(person.uid))]);
    } finally {
      _loadingMore = false;
    }
  }
}

/// What the server lets the member see of someone: the name and the answers,
/// and for a match the bio too. Photos never come this way.
final memberProfileProvider = FutureProvider.autoDispose
    .family<PublicProfile?, String>((ref, uid) async => (await ref
        .read(discoveryRepositoryProvider)
        .getPublicProfilesByIds({uid}))[uid]);

/// The name to show for someone known only by id. Empty while it loads, so no
/// nickname flashes before the real name.
String watchMemberName(WidgetRef ref, String uid) {
  final profile = ref.watch(memberProfileProvider(uid));
  if (profile.isLoading && !profile.hasValue) return '';
  return profile.valueOrNull?.nameOr(true) ?? anonymousAlias(uid);
}

/// Whether that member's photo is verified. Not until it is known.
bool watchMemberVerified(WidgetRef ref, String uid) =>
    ref.watch(memberProfileProvider(uid)).valueOrNull?.verified ?? false;

/// Names and figures for the member's own block list.
final blockedMembersProvider =
    FutureProvider.autoDispose<Map<String, PublicProfile>>((ref) async {
  final ids = await ref.watch(personalBlocksProvider.future);
  final repository = ref.read(discoveryRepositoryProvider);
  return ids.isEmpty || repository is! BlockedMembers
      ? const {}
      : (repository as BlockedMembers).getBlockedMembers(ids);
});
