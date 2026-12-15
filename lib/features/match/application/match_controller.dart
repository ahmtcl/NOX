import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../safety/application/safety_controller.dart';
import '../data/firestore_match_repository.dart';
import '../domain/match.dart';
import '../domain/match_repository.dart';

final matchRepositoryProvider = Provider<MatchRepository>((ref) =>
    FirestoreMatchRepository(safety: ref.read(safetyRepositoryProvider)));

final matchControllerProvider =
    StreamNotifierProvider.autoDispose<MatchController, List<NoxMatch>>(
        MatchController.new);

class MatchController extends AutoDisposeStreamNotifier<List<NoxMatch>> {
  @override
  Stream<List<NoxMatch>> build() {
    final auth = ref.watch(
        authControllerProvider.select((auth) => (auth.status, auth.user?.id)));
    if (auth.$1 != AuthStatus.authenticated || auth.$2 == null) {
      return Stream.value([]);
    }
    final repository = ref.watch(matchRepositoryProvider);
    return repository is WatchMatchRepository
        ? repository.watchMatches(auth.$2!)
        : Stream.fromFuture(repository.getMatches(auth.$2!));
  }

  Future<void> retry() async {
    ref.invalidateSelf();
    try {
      await future;
    } catch (_) {
      // The provider exposes the stream error to the existing retry UI.
    }
  }
}
