import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/voice_api.dart';
import '../data/voice_device.dart';

/// Keep in sync with functions/voice.js.
const voiceLimit = Duration(seconds: 60);

final voiceApiProvider = Provider<VoiceApi>((ref) => CallableVoiceApi());
final voiceRecorderProvider = Provider.autoDispose<VoiceRecorder>((ref) {
  final recorder = PhoneRecorder();
  ref.onDispose(recorder.dispose);
  return recorder;
});
final voiceSpeakerProvider = Provider.autoDispose<VoiceSpeaker>((ref) {
  final speaker = PhoneSpeaker();
  ref.onDispose(speaker.dispose);
  return speaker;
});

class VoicePlayback {
  const VoicePlayback(
      {this.id,
      this.loading = false,
      this.position = Duration.zero,
      this.failed = false});

  /// The recording that loads, plays or could not be played.
  final String? id;
  final bool loading, failed;
  final Duration position;
}

final voicePlaybackProvider =
    NotifierProvider.autoDispose<VoicePlaybackController, VoicePlayback>(
        VoicePlaybackController.new);

/// One recording at a time; the next one ends the one before.
class VoicePlaybackController extends AutoDisposeNotifier<VoicePlayback> {
  /// Heard ones play again without asking the server.
  static const _kept = 20;
  final _heard = <String, Uint8List>{};
  late VoiceSpeaker _speaker;
  var _turn = 0;
  var _gone = false;

  @override
  VoicePlayback build() {
    _speaker = ref.watch(voiceSpeakerProvider);
    ref.onDispose(() => _gone = true);
    return const VoicePlayback();
  }

  Future<void> toggle(String id, Future<Uint8List> Function() load) async {
    final running = state.id == id && !state.failed;
    await stop();
    if (running || _gone) return;
    final turn = ++_turn;
    bool current() => !_gone && turn == _turn;
    state = VoicePlayback(id: id, loading: true);
    try {
      final audio = _heard[id] ?? await load();
      if (!current()) return;
      _heard[id] = audio;
      if (_heard.length > _kept) _heard.remove(_heard.keys.first);
      state = VoicePlayback(id: id);
      await _speaker.play(audio, (position) {
        if (current()) state = VoicePlayback(id: id, position: position);
      });
      if (current()) state = const VoicePlayback();
    } catch (_) {
      if (current()) state = VoicePlayback(id: id, failed: true);
    }
  }

  Future<void> stop() async {
    _turn++;
    if (!_gone) state = const VoicePlayback();
    await _speaker.stop();
  }

  /// A draft that was sent or thrown away must not be heard again.
  void forget(String id) => _heard.remove(id);
}
