import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../application/voice_controller.dart';

/// Minutes and seconds. Between two buttons there is little room to grow.
class VoiceClock extends StatelessWidget {
  const VoiceClock(this.seconds, {super.key});
  final int seconds;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Text(
          '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}'));
}

/// Play, how far it is, and how long it lasts. Takes the colour around it.
class VoicePlayerRow extends ConsumerWidget {
  const VoicePlayerRow(
      {super.key, required this.id, required this.seconds, required this.load});
  final String id;
  final int seconds;
  final Future<Uint8List> Function() load;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final now = ref.watch(voicePlaybackProvider
        .select((playback) => playback.id == id ? playback : null));
    final active = now != null && !now.failed;
    final ink = DefaultTextStyle.of(context).style.color!;
    final done = active && !now.loading
        ? (now.position.inMilliseconds / (seconds * 1000)).clamp(0.0, 1.0)
        : 0.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        IconButton(
            tooltip: active ? l.voiceStop : l.voicePlay(seconds),
            onPressed: () =>
                ref.read(voicePlaybackProvider.notifier).toggle(id, load),
            icon: now?.loading ?? false
                ? SizedBox.square(
                    dimension: 22,
                    child:
                        CircularProgressIndicator(strokeWidth: 2.5, color: ink))
                : Icon(active ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    size: 32, color: ink)),
        Expanded(
            child: ExcludeSemantics(
                child: LinearProgressIndicator(
                    value: done,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(3),
                    color: ink,
                    backgroundColor: ink.withValues(alpha: .25)))),
        const SizedBox(width: 10),
        VoiceClock(active ? now.position.inSeconds.clamp(0, seconds) : seconds),
        const SizedBox(width: 4),
      ]),
      if (now?.failed ?? false)
        Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 4),
            child: Text(l.voiceFailed)),
    ]);
  }
}
