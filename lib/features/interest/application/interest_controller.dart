import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../premium/application/membership_controller.dart';
import '../../safety/application/safety_controller.dart';
import '../../match/application/match_controller.dart';
import '../../match/domain/match.dart';
import '../data/firestore_interest_repository.dart';
import '../domain/interaction.dart';
import '../domain/interest_repository.dart';
export '../../premium/application/membership_controller.dart'
    show premiumStateProvider, incomingAccessProvider;

final interestRepositoryProvider = Provider<InterestRepository>((ref) =>
    FirestoreInterestRepository(safety: ref.read(safetyRepositoryProvider)));
final interestControllerProvider =
    NotifierProvider<InterestController, AsyncValue<void>>(
        InterestController.new);
final incomingInterestSummaryProvider =
    FutureProvider.family<IncomingInterestSummary, String>((ref, uid) =>
        ref.read(interestRepositoryProvider).incomingSummary(uid));

class InterestController extends Notifier<AsyncValue<void>> {
  var _busy = false;
  @override
  AsyncValue<void> build() => const AsyncData(null);
  Future<bool> send(Interaction item) async {
    return (await sendWithMatch(item)).sent;
  }

  Future<InteractionSendResult> sendWithMatch(Interaction item) async {
    if (_busy) return const InteractionSendResult();
    if (item.type == InteractionType.specialInterest &&
        !ref.read(canSendSpecialProvider)) {
      state = const AsyncError(
          InterestFailure('premiumRequired'), StackTrace.empty);
      return const InteractionSendResult();
    }
    _busy = true;
    state = const AsyncLoading();
    try {
      final repository = ref.read(interestRepositoryProvider);
      NoxMatch? match;
      if (repository is AtomicInterestRepository) {
        match = await repository.submitWithMatch(item);
      } else {
        await repository.submit(item);
        if (item.type != InteractionType.pass) {
          match = await ref
              .read(matchRepositoryProvider)
              .createMatchIfNeeded(item.fromUid, item.toUid);
        }
      }
      state = const AsyncData(null);
      if (match != null) ref.invalidate(matchControllerProvider);
      return InteractionSendResult(sent: true, createdMatch: match);
    } on InterestFailure catch (e) {
      state = AsyncError(e, StackTrace.empty);
      return const InteractionSendResult();
    } catch (error, stack) {
      state = AsyncError(const InterestFailure('saveFailed'), stack);
      return const InteractionSendResult();
    } finally {
      _busy = false;
    }
  }
}

class InteractionSendResult {
  const InteractionSendResult({this.sent = false, this.createdMatch});
  final bool sent;
  final NoxMatch? createdMatch;
}
