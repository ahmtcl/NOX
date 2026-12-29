import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../premium/application/membership_controller.dart';
import '../../premium/domain/membership.dart';
import '../data/trip_repository.dart';

final tripRepositoryProvider =
    Provider<TripRepository>((ref) => FirestoreTripRepository());

final _storedTripProvider = StreamProvider<Trip?>((ref) {
  final uid = ref.watch(authControllerProvider
      .select((s) => s.status == AuthStatus.authenticated ? s.user?.id : null));
  return uid == null
      ? Stream.value(null)
      : ref.watch(tripRepositoryProvider).watch(uid);
});

/// The trip discovery follows right now. The server applies the same: only
/// with Deluxe, and only until it ends.
final tripProvider = Provider<Trip?>((ref) {
  final trip = ref.watch(_storedTripProvider).valueOrNull;
  final plan = ref.watch(membershipProvider.select((m) => m.valueOrNull?.plan));
  return trip != null &&
          plan == MembershipPlan.deluxe &&
          trip.until.isAfter(DateTime.now())
      ? trip
      : null;
});
