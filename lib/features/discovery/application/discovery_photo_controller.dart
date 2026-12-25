import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/discovery_photo_api.dart';

final discoveryPhotoApiProvider =
    Provider<DiscoveryPhotoApi>((_) => CallableDiscoveryPhotoApi());

/// The photo of one member, by uid. An error means the card shows their
/// character instead.
final discoveryPhotoProvider = AsyncNotifierProvider.autoDispose
    .family<DiscoveryPhotoController, DiscoveryPhoto, String>(
        DiscoveryPhotoController.new);

class DiscoveryPhotoController
    extends AutoDisposeFamilyAsyncNotifier<DiscoveryPhoto, String> {
  bool _gone = false;

  @override
  Future<DiscoveryPhoto> build(String arg) {
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    _gone = false;
    ref.onDispose(() => _gone = true);
    return ref.watch(discoveryPhotoApiProvider).look(arg);
  }

  /// Both keep the photo as it was when the server cannot be reached.
  Future<bool> guess(String question, String option) =>
      _change((api) => api.guess(arg, question, option));
  Future<bool> open() => _change((api) => api.open(arg));

  Future<bool> _change(
      Future<DiscoveryPhoto> Function(DiscoveryPhotoApi) ask) async {
    try {
      final photo = await ask(ref.read(discoveryPhotoApiProvider));
      if (!_gone) state = AsyncData(photo);
      return true;
    } catch (_) {
      return false;
    }
  }
}
