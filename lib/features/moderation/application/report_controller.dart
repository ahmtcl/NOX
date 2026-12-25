import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/report_api.dart';

final reportApiProvider = Provider<ReportApi>((ref) => CallableReportApi());

final reportQueueProvider =
    FutureProvider.autoDispose<({int total, List<ReportedMember> items})>(
        (ref) {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return ref.watch(reportApiProvider).waiting();
});

final restrictedMembersProvider =
    FutureProvider.autoDispose<List<RestrictedMember>>((ref) {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return ref.watch(reportApiProvider).restricted();
});

/// Holds private messages, so it is forgotten once the page is closed.
final reportCaseProvider = FutureProvider.autoDispose
    .family<ReportCase, String>(
        (ref, uid) => ref.watch(reportApiProvider).open(uid));
