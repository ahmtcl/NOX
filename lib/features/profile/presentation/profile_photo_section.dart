import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../application/profile_photo_controller.dart';
import '../application/profile_setup_controller.dart';
import '../data/photo_check_api.dart';
import '../domain/profile_photo.dart';
import '../domain/user_profile.dart';
import 'discovery_preferences_page.dart';

class ProfilePhotoSection extends ConsumerWidget {
  const ProfilePhotoSection({super.key, required this.references});
  final List<String> references;

  static String _message(String code) => switch (code) {
        'unsupported' =>
          'Bu dosya açılamadı. JPEG, PNG veya WebP bir fotoğraf seç.',
        'tooLarge' => 'Bu fotoğraf çok büyük. Başka bir fotoğraf seç.',
        'limit' => 'En fazla $maximumProfilePhotos fotoğraf ekleyebilirsin.',
        'pickFailed' =>
          'Fotoğraflarına erişilemedi. Telefon ayarlarından izin verip tekrar dene.',
        'networkError' =>
          'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.',
        _ => 'Fotoğraf işlemi tamamlanamadı. Tekrar deneyebilirsin.',
      };

  Future<void> _confirmRemove(
      BuildContext context, WidgetRef ref, String reference) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Fotoğraf silinsin mi?'),
                content: const Text('Bu işlem geri alınamaz.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Vazgeç')),
                  TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Fotoğrafı sil')),
                ]));
    if (confirmed == true && context.mounted) {
      await ref.read(profilePhotoControllerProvider.notifier).remove(reference);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profilePhotoControllerProvider);
    final l = AppLocalizations.of(context);
    final checks = references.isEmpty
        ? const <String, PhotoCheck>{}
        : ref.watch(photoChecksProvider(references.join('\n'))).valueOrNull ??
            const <String, PhotoCheck>{};
    // A missing face matters only on the photo strangers would see.
    PhotoCheck shown(String reference) {
      final check = checks[reference] ?? PhotoCheck.ok;
      return check == PhotoCheck.noFace && reference != references.first
          ? PhotoCheck.ok
          : check;
    }

    final notes = [
      for (final check in const [
        PhotoCheck.rejected,
        PhotoCheck.review,
        PhotoCheck.pending,
        PhotoCheck.noFace
      ])
        if (references.any((reference) => shown(reference) == check))
          l.photoCheckNote(check.name)
    ];
    final full = references.length >= maximumProfilePhotos;
    return NoxCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Fotoğrafların (${references.length}/$maximumProfilePhotos)',
          style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      Text(l.photoSectionBody,
          style: const TextStyle(color: NoxPalette.muted, height: 1.45)),
      const SizedBox(height: 12),
      if (references.isNotEmpty) ...[
        // One row, so photos never stretch the page.
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 8, children: [
              for (final (index, reference) in references.indexed)
                _Thumbnail(
                    key: ValueKey(reference),
                    number: index + 1,
                    reference: reference,
                    check: shown(reference),
                    onRemove: state.busy
                        ? null
                        : () => _confirmRemove(context, ref, reference)),
            ])),
        for (final note in notes)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(note, style: const TextStyle(height: 1.45))),
        const SizedBox(height: 12),
      ],
      OutlinedButton.icon(
          onPressed: state.busy || full
              ? null
              : () => ref.read(profilePhotoControllerProvider.notifier).add(),
          icon: state.busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.add_a_photo_outlined),
          label: Text(state.busy ? 'İşleniyor…' : 'Fotoğraf ekle')),
      if (state.errorCode != null)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
                liveRegion: true,
                child: Text(_message(state.errorCode!),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error)))),
      _InDiscovery(hasPhoto: references.isNotEmpty),
    ]));
  }
}

/// The member's own choice; off until they turn it on.
class _InDiscovery extends ConsumerStatefulWidget {
  const _InDiscovery({required this.hasPhoto});
  final bool hasPhoto;

  @override
  ConsumerState<_InDiscovery> createState() => _InDiscoveryState();
}

class _InDiscoveryState extends ConsumerState<_InDiscovery> {
  bool _saving = false;

  Future<void> _save(bool show) async {
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(profileRepositoryProvider)
          .updatePreferences(UserPreferences(uid: uid, photoInDiscovery: show));
      ref.invalidate(discoveryPreferencesProvider);
      await ref.read(discoveryPreferencesProvider.future);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.photoSwitchFailed)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final preferences = ref.watch(discoveryPreferencesProvider);
    final on = preferences.valueOrNull?.photoInDiscovery ?? false;
    return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        visualDensity: const VisualDensity(vertical: -4),
        title: Text(l.photoSwitchTitle),
        subtitle: Text(
            on && !widget.hasPhoto ? l.photoSwitchEmpty : l.photoSwitchBody),
        value: on,
        onChanged: _saving || !preferences.hasValue ? null : _save);
  }
}

class _Thumbnail extends ConsumerWidget {
  const _Thumbnail(
      {super.key,
      required this.number,
      required this.reference,
      required this.check,
      required this.onRemove});
  final int number;
  final String reference;
  final PhotoCheck check;
  final VoidCallback? onRemove;

  static const _unavailable = Center(
      child: Icon(Icons.broken_image_outlined,
          color: NoxPalette.text, semanticLabel: 'Fotoğraf yüklenemedi'));

  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
      width: 96,
      height: 128,
      child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ColoredBox(
              color: NoxPalette.raised,
              child: Stack(fit: StackFit.expand, children: [
                ref.watch(ownPhotoProvider(reference)).when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => _unavailable,
                    data: (bytes) => Image.memory(bytes,
                        fit: BoxFit.cover,
                        cacheWidth: 288,
                        semanticLabel: 'Fotoğraf $number',
                        errorBuilder: (_, __, ___) => _unavailable)),
                if (check != PhotoCheck.ok)
                  Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                          width: double.infinity,
                          color: NoxPalette.ground.withValues(alpha: .85),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 5),
                          child: Text(
                              AppLocalizations.of(context)
                                  .photoCheckLabel(check.name),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelSmall))),
                Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                        tooltip: '$number. fotoğrafı sil',
                        onPressed: onRemove,
                        style: IconButton.styleFrom(
                            backgroundColor:
                                NoxPalette.ground.withValues(alpha: .85)),
                        icon: const Icon(Icons.close,
                            size: 18, color: NoxPalette.text))),
              ]))));
}
