import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../premium/application/membership_controller.dart';
import '../../premium/domain/membership.dart';
import '../data/presence_repository.dart';

final presenceRepositoryProvider =
    Provider<PresenceRepository>((ref) => FirestorePresenceRepository());

final presenceProvider = StreamProvider<Presence>((ref) {
  final uid = ref.watch(authControllerProvider
      .select((s) => s.status == AuthStatus.authenticated ? s.user?.id : null));
  return uid == null
      ? Stream.value(const Presence(PresenceMode.open))
      : ref.watch(presenceRepositoryProvider).watch(uid);
});

/// Why discovery is closed to the member right now.
enum DeckClosed { away, incognitoOver }

/// Nothing known means open: the server decides on its own.
final deckClosedProvider = Provider<DeckClosed?>((ref) {
  final presence = ref.watch(presenceProvider).valueOrNull;
  final now = DateTime.now();
  switch (presence?.modeAt(now)) {
    case null || PresenceMode.open:
      return null;
    case PresenceMode.incognito:
      final plan =
          ref.watch(membershipProvider.select((m) => m.valueOrNull?.plan));
      return plan == null || plan == MembershipPlan.deluxe
          ? null
          : DeckClosed.incognitoOver;
    case PresenceMode.away:
      if (presence?.until case final until?) {
        // Look again when the break is over; timers are not exact over days.
        final left = until.difference(now) + const Duration(seconds: 1);
        const longest = Duration(hours: 1);
        final timer =
            Timer(left < longest ? left : longest, () => ref.invalidateSelf());
        ref.onDispose(timer.cancel);
      }
      return DeckClosed.away;
  }
});
