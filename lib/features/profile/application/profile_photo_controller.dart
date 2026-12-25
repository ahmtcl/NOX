import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../data/firebase_profile_photo_repository.dart';
import '../data/photo_check_api.dart';
import '../domain/profile_photo.dart';
import 'personal_profile_provider.dart';

final profilePhotoRepositoryProvider =
    Provider<ProfilePhotoRepository>((ref) => FirebaseProfilePhotoRepository());

/// Returns the chosen file's bytes, or null when the member cancels.
final photoPickerProvider =
    Provider<Future<Uint8List?> Function()>((ref) => () async {
          final file = await ImagePicker().pickImage(
              source: ImageSource.gallery,
              maxWidth: 1600,
              maxHeight: 1600,
              requestFullMetadata: false);
          return file?.readAsBytes();
        });

/// Decoding is slow enough to drop frames, so it runs off the UI isolate.
final photoPreparerProvider = Provider<Future<Uint8List> Function(Uint8List)>(
    (ref) => (bytes) => compute(prepareProfilePhoto, bytes));

final ownPhotoProvider =
    FutureProvider.autoDispose.family<Uint8List, String>((ref, reference) {
  final uid = ref.watch(authControllerProvider.select((s) => s.user?.id));
  if (uid == null) throw const PhotoFailure('loadFailed');
  return ref.watch(profilePhotoRepositoryProvider).load(uid, reference);
});

final photoCheckApiProvider =
    Provider<PhotoCheckApi>((ref) => CallablePhotoCheckApi());

/// Verdicts by photo reference. The key is the gallery itself, so a new or
/// removed photo asks again.
final photoChecksProvider = FutureProvider.autoDispose
    .family<Map<String, PhotoCheck>, String>((ref, gallery) async {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  final references = gallery.split('\n');
  final checks = await ref.watch(photoCheckApiProvider).own();
  // The gallery changed while the server was looking.
  if (checks.length != references.length) return const {};
  return Map.fromIterables(references, checks);
});

class PhotoActionState {
  const PhotoActionState({this.busy = false, this.errorCode});
  final bool busy;
  final String? errorCode;
}

final profilePhotoControllerProvider =
    NotifierProvider<ProfilePhotoController, PhotoActionState>(
        ProfilePhotoController.new);

class ProfilePhotoController extends Notifier<PhotoActionState> {
  @override
  PhotoActionState build() {
    // Start clean when the signed-in account changes.
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    return const PhotoActionState();
  }

  String? get _uid {
    final auth = ref.read(authControllerProvider);
    return auth.status == AuthStatus.authenticated ? auth.user?.id : null;
  }

  Future<void> add() => _run((uid) async {
        final Uint8List? picked;
        try {
          picked = await ref.read(photoPickerProvider)();
        } catch (_) {
          throw const PhotoFailure('pickFailed');
        }
        if (picked == null) return false;
        final jpeg = await ref.read(photoPreparerProvider)(picked);
        // Never store one account's photo under another.
        if (_uid != uid) return false;
        await ref.read(profilePhotoRepositoryProvider).add(uid, jpeg);
        return true;
      });

  Future<void> remove(String reference) => _run((uid) async {
        await ref.read(profilePhotoRepositoryProvider).remove(uid, reference);
        return true;
      });

  /// [action] reports whether the profile may have changed.
  Future<void> _run(Future<bool> Function(String uid) action) async {
    final uid = _uid;
    if (uid == null || state.busy) return;
    state = const PhotoActionState(busy: true);
    String? errorCode;
    var changed = true;
    try {
      changed = await action(uid);
    } on PhotoFailure catch (error) {
      errorCode = error.code;
    } catch (_) {
      errorCode = 'saveFailed';
    }
    if (_uid != uid) return;
    state = PhotoActionState(errorCode: errorCode);
    if (changed) ref.invalidate(personalProfileProvider);
  }
}
