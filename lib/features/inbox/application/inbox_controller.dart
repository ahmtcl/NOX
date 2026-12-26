import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../standing/application/standing_controller.dart';
import '../data/inbox_repository.dart';

final inboxRepositoryProvider =
    Provider<InboxRepository>((ref) => FirestoreInboxRepository());

/// Entries by session id. Without it the app still works, only unmarked.
final inboxProvider = StreamProvider<Map<String, InboxEntry>>((ref) {
  final uid = ref.watch(authControllerProvider
      .select((s) => s.status == AuthStatus.authenticated ? s.user?.id : null));
  if (uid == null || ref.watch(accountRestrictedProvider)) {
    return Stream.value(const {});
  }
  return ref
      .watch(inboxRepositoryProvider)
      .watch(uid)
      .map((entries) => {for (final entry in entries) entry.sessionId: entry});
});

final inboxEntryProvider = Provider.family<InboxEntry?, String>(
    (ref, id) => ref.watch(inboxProvider).valueOrNull?[id]);

/// How many conversations hold something new.
final unreadChatsProvider = Provider<int>((ref) =>
    ref
        .watch(inboxProvider)
        .valueOrNull
        ?.values
        .where((entry) => entry.unread > 0)
        .length ??
    0);

/// Changes when a conversation appears, moves on or goes away; null while
/// nothing is known yet.
final inboxStagesProvider = Provider<String?>((ref) {
  final entries = ref.watch(inboxProvider).valueOrNull?.values;
  if (entries == null) return null;
  return ([
    for (final e in entries) '${e.sessionId} ${e.status.name} ${e.index}'
  ]..sort())
      .join('\n');
});
