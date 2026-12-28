import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

enum MicrophoneAccess {
  allowed,

  /// The phone asked just now, so nobody is holding the button any more.
  justAllowed,
  refused
}

abstract interface class VoiceRecorder {
  Future<MicrophoneAccess> access();
  Future<void> start();

  /// The recording, or null if there is none.
  Future<Uint8List?> stop();
  Future<void> discard();
  Future<void> dispose();
}

abstract interface class VoiceSpeaker {
  /// Completes when the recording is over or [stop] was called.
  Future<void> play(Uint8List audio, void Function(Duration) onPosition);
  Future<void> stop();
  Future<void> dispose();
}

/// Recordings only pass through the temporary folder; nothing stays there.
Future<File> _temporary() async => File(
    '${(await getTemporaryDirectory()).path}/voice_${DateTime.now().microsecondsSinceEpoch}.m4a');
Future<void> _remove(File? file) async {
  try {
    await file?.delete();
  } on FileSystemException {
    // Already gone.
  }
}

class PhoneRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();
  File? _file;

  @override
  Future<MicrophoneAccess> access() async {
    if (await _recorder.hasPermission(request: false)) {
      return MicrophoneAccess.allowed;
    }
    return await _recorder.hasPermission()
        ? MicrophoneAccess.justAllowed
        : MicrophoneAccess.refused;
  }

  @override
  Future<void> start() async {
    final file = _file = await _temporary();
    await _recorder.start(
        // Speech needs little; a minute stays around 250 KB.
        const RecordConfig(
            bitRate: 32000,
            sampleRate: 22050,
            numChannels: 1,
            androidConfig: AndroidRecordConfig(manageBluetooth: false)),
        path: file.path);
  }

  @override
  Future<Uint8List?> stop() async {
    final file = _file;
    _file = null;
    try {
      await _recorder.stop();
      return file != null && await file.exists()
          ? await file.readAsBytes()
          : null;
    } finally {
      await _remove(file);
    }
  }

  @override
  Future<void> discard() async {
    final file = _file;
    _file = null;
    try {
      await _recorder.cancel();
    } finally {
      await _remove(file);
    }
  }

  @override
  Future<void> dispose() async {
    if (_file != null) await discard();
    await _recorder.dispose();
  }
}

class PhoneSpeaker implements VoiceSpeaker {
  final _player = AudioPlayer();
  Completer<void>? _over;

  @override
  Future<void> play(Uint8List audio, void Function(Duration) onPosition) async {
    await stop();
    final over = _over = Completer<void>();
    final file = await _temporary();
    final watching = [
      _player.onPositionChanged.listen(onPosition),
      _player.onPlayerComplete.listen((_) {
        if (!over.isCompleted) over.complete();
      }),
    ];
    try {
      await file.writeAsBytes(audio, flush: true);
      if (!over.isCompleted) {
        await _player.play(DeviceFileSource(file.path, mimeType: 'audio/mp4'));
      }
      await over.future;
    } finally {
      for (final one in watching) {
        await one.cancel();
      }
      await _remove(file);
    }
  }

  @override
  Future<void> stop() async {
    final over = _over;
    _over = null;
    if (over == null || over.isCompleted) return;
    over.complete();
    await _player.stop();
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _player.dispose();
  }
}
