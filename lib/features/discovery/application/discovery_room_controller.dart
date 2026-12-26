import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../inbox/application/inbox_controller.dart';
import '../../safety/application/safety_controller.dart';
import '../domain/discovery_session.dart';
import '../domain/discovery_session_repository.dart';
import 'three_questions_controller.dart';

final discoveryRoomProvider = FutureProvider.autoDispose
    .family<List<DiscoverySession>, String>((ref, uid) async {
  if (uid.isEmpty) throw const DiscoverySessionFailure('notParticipant');
  // The list comes from the server; look again when a conversation is new,
  // moved on or went away. Messages alone do not change it.
  ref.listen(inboxStagesProvider, (before, now) {
    if (before != null && now != null) ref.invalidateSelf();
  });
  final sessions = await ref
      .watch(discoverySessionRepositoryProvider)
      .getSessionsForUser(uid);
  final ownBlocks =
      await ref.watch(safetyRepositoryProvider).getBlockedUserIds(uid);
  if (sessions.any((s) => s.userAUid != uid && s.userBUid != uid)) {
    throw const DiscoverySessionFailure('notParticipant');
  }
  return sessions
      .where((s) =>
          !ownBlocks.contains(s.userAUid == uid ? s.userBUid : s.userAUid))
      .toList();
});

String discoverySessionLocation(DiscoverySession session) {
  final target = session.status == DiscoverySessionStatus.questions
      ? 'questions'
      : 'hidden-chat';
  return Uri(
      path: '/discovery/sessions/${session.id}/$target',
      queryParameters: {
        'userA': session.userAUid,
        'userB': session.userBUid
      }).toString();
}
