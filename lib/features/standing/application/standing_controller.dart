import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../data/standing_repository.dart';

final standingRepositoryProvider =
    Provider<StandingRepository>((ref) => FirestoreStandingRepository());

final standingProvider = StreamProvider<Standing?>((ref) {
  final uid = ref.watch(authControllerProvider
      .select((s) => s.status == AuthStatus.authenticated ? s.user?.id : null));
  return uid == null
      ? Stream.value(null)
      : ref.watch(standingRepositoryProvider).watch(uid);
});

/// The decision the member has to see now, and null again once it is over.
/// Nothing known means nothing shown: the server refuses on its own.
final standingNoticeProvider = Provider<Standing?>((ref) {
  final standing = ref.watch(standingProvider).valueOrNull;
  final now = DateTime.now();
  if (standing == null || !standing.noticeAt(now)) return null;
  final until = standing.until;
  if (until != null) {
    // Look again when the time is up; a long wait is split, as timers are not
    // exact over days.
    final left = until.difference(now) + const Duration(seconds: 1);
    const longest = Duration(hours: 1);
    final timer =
        Timer(left < longest ? left : longest, () => ref.invalidateSelf());
    ref.onDispose(timer.cancel);
  }
  return standing;
});

/// Whether NOX is closed to this account right now.
final accountRestrictedProvider = Provider<bool>((ref) =>
    ref.watch(standingNoticeProvider)?.restrictsAt(DateTime.now()) ?? false);
