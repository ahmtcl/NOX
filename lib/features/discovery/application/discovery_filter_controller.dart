import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/application/auth_controller.dart';
import '../../premium/application/membership_controller.dart';
import '../../premium/domain/membership.dart';
import '../domain/discovery_filter.dart';

/// The member's filter, kept on this phone only.
final discoveryFilterProvider =
    AsyncNotifierProvider<DiscoveryFilterController, DiscoveryFilter>(
        DiscoveryFilterController.new);

/// How many filters shape the list, counting only those the plan includes.
final activeFilterCountProvider = Provider<int>((ref) {
  final plan =
      ref.watch(membershipProvider).valueOrNull?.plan ?? MembershipPlan.free;
  return ref.watch(discoveryFilterProvider).valueOrNull?.within(plan).count ??
      0;
});

class DiscoveryFilterController extends AsyncNotifier<DiscoveryFilter> {
  String _key(String uid) => 'discovery_filter_$uid';

  @override
  Future<DiscoveryFilter> build() async {
    final uid =
        ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    if (uid == null) return const DiscoveryFilter();
    try {
      final saved =
          (await SharedPreferences.getInstance()).getString(_key(uid));
      if (saved != null) {
        return DiscoveryFilter.fromJson(
            jsonDecode(saved) as Map<String, dynamic>);
      }
    } catch (_) {
      // An unreadable choice must not stand between a member and discovery.
    }
    return const DiscoveryFilter();
  }

  Future<void> apply(DiscoveryFilter filter) async {
    final uid = ref.read(authControllerProvider).user?.id;
    state = AsyncData(filter);
    if (uid == null) return;
    try {
      await (await SharedPreferences.getInstance())
          .setString(_key(uid), jsonEncode(filter.toJson()));
    } catch (_) {
      // It still applies until the app closes.
    }
  }
}
