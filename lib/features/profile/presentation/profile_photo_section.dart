import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../application/profile_photo_controller.dart';
import '../domain/profile_photo.dart';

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
    final full = references.length >= maximumProfilePhotos;
    return NoxCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Fotoğrafların (${references.length}/$maximumProfilePhotos)',
          style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      const Text(
          'Fotoğrafların, ikiniz de profil açmayı kabul edene kadar gizli kalır.',
          style: TextStyle(color: NoxPalette.muted, height: 1.45)),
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
                    onRemove: state.busy
                        ? null
                        : () => _confirmRemove(context, ref, reference)),
            ])),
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
    ]));
  }
}

class _Thumbnail extends ConsumerWidget {
  const _Thumbnail(
      {super.key,
      required this.number,
      required this.reference,
      required this.onRemove});
  final int number;
  final String reference;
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
