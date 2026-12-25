import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/photo_review_api.dart';

final photoReviewApiProvider =
    Provider<PhotoReviewApi>((ref) => CallablePhotoReviewApi());

final photoReviewerProvider = FutureProvider.autoDispose<bool>((ref) async {
  final uid = ref.watch(authControllerProvider.select((s) => s.user?.id));
  return uid != null && await ref.watch(photoReviewApiProvider).allowed();
});

/// One picture at a time, forgotten once it is no longer on screen.
final reviewedPhotoProvider = FutureProvider.autoDispose
    .family<ReviewedPhoto?, String>(
        (ref, id) => ref.watch(photoReviewApiProvider).photo(id));

class PhotoQueue {
  const PhotoQueue(this.items, this.total);
  final List<WaitingPhoto> items;

  /// Everything that waits, also what has not been loaded yet.
  final int total;
}

final photoQueueProvider =
    AsyncNotifierProvider.autoDispose<PhotoQueueController, PhotoQueue>(
        PhotoQueueController.new);

class PhotoQueueController extends AutoDisposeAsyncNotifier<PhotoQueue> {
  @override
  Future<PhotoQueue> build() async {
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    final waiting = await ref.watch(photoReviewApiProvider).waiting();
    return PhotoQueue(waiting.items, waiting.total);
  }

  /// Takes a photo off the list, and fetches more once the loaded ones are done.
  void remove(String id) {
    final queue = state.valueOrNull;
    if (queue == null || queue.items.every((item) => item.id != id)) return;
    final left = [
      for (final item in queue.items)
        if (item.id != id) item
    ];
    if (left.isEmpty && queue.total > 1) {
      ref.invalidateSelf();
    } else {
      state = AsyncData(PhotoQueue(left, queue.total - 1));
    }
  }

  void later() {
    final queue = state.valueOrNull;
    if (queue == null || queue.items.length < 2) return;
    state = AsyncData(
        PhotoQueue([...queue.items.skip(1), queue.items.first], queue.total));
  }

  Future<void> decide(WaitingPhoto item, String sha, bool approve) async {
    await ref.read(photoReviewApiProvider).decide(
        item.id, sha, approve ? PhotoDecision.approve : PhotoDecision.reject);
    remove(item.id);
  }

  Future<void> undo(WaitingPhoto item, String sha) async {
    await ref
        .read(photoReviewApiProvider)
        .decide(item.id, sha, PhotoDecision.undo);
    final queue = state.valueOrNull;
    if (queue == null || queue.items.any((other) => other.id == item.id)) {
      ref.invalidateSelf();
    } else {
      state = AsyncData(PhotoQueue([item, ...queue.items], queue.total + 1));
    }
  }
}
