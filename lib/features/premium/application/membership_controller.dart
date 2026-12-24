import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/membership_api.dart';
import '../domain/membership.dart';

final membershipApiProvider =
    Provider<MembershipApi>((ref) => CallableMembershipApi());

final membershipProvider =
    AsyncNotifierProvider<MembershipController, Membership>(
        MembershipController.new);

/// Whether the member has either paid plan.
final premiumStateProvider = Provider<bool>(
    (ref) => ref.watch(membershipProvider).valueOrNull?.paid ?? false);

/// Special Interest comes with a plan or from a bought pack.
final canSendSpecialProvider = Provider<bool>((ref) =>
    ref.watch(premiumStateProvider) ||
    (ref.watch(membershipProvider).valueOrNull?.extraSpecials ?? 0) > 0);

/// Seeing who is interested belongs to Deluxe.
final incomingAccessProvider = Provider<bool>((ref) =>
    ref.watch(membershipProvider).valueOrNull?.plan == MembershipPlan.deluxe);

/// A copy of the server's numbers. The server decides on every answer; these
/// only keep the screen in step between two calls.
class MembershipController extends AsyncNotifier<Membership> {
  @override
  Future<Membership> build() async {
    final uid =
        ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    if (uid == null) return const Membership();
    // The wait or the plan may have ended while the app was in the background.
    final listener = AppLifecycleListener(onResume: refresh);
    ref.onDispose(listener.dispose);
    return ref.read(membershipApiProvider).load();
  }

  /// Reads the numbers again; on failure the known ones stay.
  Future<Membership?> refresh() async {
    final uid = ref.read(authControllerProvider).user?.id;
    try {
      final next = await ref.read(membershipApiProvider).load();
      if (ref.read(authControllerProvider).user?.id == uid) {
        state = AsyncData(next);
      }
    } catch (_) {}
    return state.valueOrNull;
  }

  /// Starts a boost; a [BoostFailure] reaches the caller.
  Future<void> boost() async =>
      state = AsyncData(await ref.read(membershipApiProvider).boost());

  void swiped() => _change((m) => m.afterSwipe());
  void sentSpecial() => _change((m) => m.afterSpecial());
  void wait(Duration time) => state =
      AsyncData((state.valueOrNull ?? const Membership()).waiting(time));

  void _change(Membership Function(Membership) next) {
    if (state.valueOrNull case final known?) state = AsyncData(next(known));
  }
}
