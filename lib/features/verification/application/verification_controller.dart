import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../auth/application/auth_controller.dart';
import '../../profile/application/personal_profile_provider.dart';
import '../data/verification_api.dart';

final verificationApiProvider =
    Provider<VerificationApi>((ref) => CallableVerificationApi());

/// The member's own state. Another gallery asks again, because the mark
/// belongs to the first photo.
final verificationProvider =
    FutureProvider.autoDispose<Verification>((ref) async {
  final uid = ref.watch(authControllerProvider.select((s) => s.user?.id));
  ref.watch(personalProfileProvider
      .select((profile) => profile.valueOrNull?.photoUrls?.join('\n')));
  if (uid == null) return const Verification(VerificationStatus.none);
  return ref.watch(verificationApiProvider).own();
});

/// A new picture from the front camera, never one from the gallery. Null when
/// the member cancels.
final selfieCameraProvider =
    Provider<Future<Uint8List?> Function()>((ref) => () async {
          final file = await ImagePicker().pickImage(
              source: ImageSource.camera,
              preferredCameraDevice: CameraDevice.front,
              maxWidth: 1280,
              maxHeight: 1280,
              requestFullMetadata: false);
          return file?.readAsBytes();
        });

final selfieQueueProvider = AsyncNotifierProvider.autoDispose<
    SelfieQueueController,
    ({int total, List<WaitingSelfie> items})>(SelfieQueueController.new);

final selfieComparisonProvider = FutureProvider.autoDispose
    .family<SelfieComparison?, String>(
        (ref, uid) => ref.watch(verificationApiProvider).comparison(uid));

class SelfieQueueController
    extends AutoDisposeAsyncNotifier<({int total, List<WaitingSelfie> items})> {
  @override
  Future<({int total, List<WaitingSelfie> items})> build() {
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    return ref.watch(verificationApiProvider).waiting();
  }

  /// Takes a member off the list, and fetches more once the loaded are done.
  void remove(String uid) {
    final queue = state.valueOrNull;
    if (queue == null || queue.items.every((item) => item.uid != uid)) return;
    final left = [
      for (final item in queue.items)
        if (item.uid != uid) item
    ];
    if (left.isEmpty && queue.total > 1) {
      ref.invalidateSelf();
    } else {
      state = AsyncData((total: queue.total - 1, items: left));
    }
  }

  void later() {
    final queue = state.valueOrNull;
    if (queue == null || queue.items.length < 2) return;
    state = AsyncData((
      total: queue.total,
      items: [...queue.items.skip(1), queue.items.first]
    ));
  }

  Future<void> decide(String uid, SelfieComparison shown,
      {String? reason}) async {
    await ref.read(verificationApiProvider).decide(uid, shown, reason: reason);
    remove(uid);
  }
}
