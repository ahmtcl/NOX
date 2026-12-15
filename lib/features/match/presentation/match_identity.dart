import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/application/auth_controller.dart';
import '../../discovery/application/profile_reveal_controller.dart';
import '../../discovery/application/three_questions_controller.dart';
import '../../discovery/data/profile_reveal_api.dart';
import '../../discovery/domain/discovery_session.dart';

/// Presentation-only identity access; a Match or route label is not consent.
final matchIdentityProvider = FutureProvider.autoDispose
    .family<RevealedProfile?, ThreeQuestionsKey>((ref, key) async {
  validateRevealKey(key);
  if (ref.watch(authControllerProvider).user?.id != key.userUid) return null;
  final session = ref.watch(revealSessionProvider(key));
  if (session.isLoading ||
      session.hasError ||
      !session.hasValue ||
      session.valueOrNull?.status != DiscoverySessionStatus.revealed)
    return null;
  final api = ref.watch(profileRevealApiProvider);
  final consent = await api.state(key.sessionId);
  if (!consent.revealed) return null;
  final identity = await api.profile(key.sessionId);
  final other = key.userUid == key.userAUid ? key.userBUid : key.userAUid;
  if (identity.profile.uid != other)
    throw const ProfileRevealFailure('accessDenied');
  return identity;
});

ThreeQuestionsKey matchIdentityKey(String a, String b, String uid) {
  final pair = [a, b]..sort();
  return (
    sessionId: DiscoverySession.idFor(a, b),
    userAUid: pair[0],
    userBUid: pair[1],
    userUid: uid
  );
}
