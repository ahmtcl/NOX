import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_talk.dart';
import '../application/voice_controller.dart';
import '../data/voice_device.dart';
import 'voice_player_row.dart';

enum _Phase { idle, starting, recording, draft }

/// The composer of the chat, with a microphone while nothing is written.
/// Holding it records until it is let go; a short tap records hands-free until
/// the next one. Nothing leaves the phone before it was offered for listening.
class VoiceComposer extends ConsumerStatefulWidget {
  const VoiceComposer(
      {super.key,
      required this.controller,
      required this.hint,
      required this.sending,
      required this.open,
      required this.onSend,
      required this.onSendVoice,
      this.onChanged,
      this.maxLength});
  final TextEditingController controller;
  final String hint;
  final bool sending;

  /// Voices open together with the photos.
  final bool open;
  final VoidCallback? onSend;
  final ValueChanged<String>? onChanged;
  final int? maxLength;

  /// Whether it was sent; the recording stays otherwise.
  final Future<bool> Function(Uint8List audio) onSendVoice;

  @override
  ConsumerState<VoiceComposer> createState() => _VoiceComposerState();
}

class _VoiceComposerState extends ConsumerState<VoiceComposer> {
  static const _draftId = 'draft';
  static const _tap = Duration(milliseconds: 400);
  var _phase = _Phase.idle;
  var _seconds = 0;

  /// Let go of before the phone had started to listen.
  var _finishEarly = false;
  DateTime? _pressed;
  Timer? _timer;
  Uint8List? _draft;

  /// Stands above the composer; a snack bar would cover the microphone.
  String? _note;
  late final VoiceRecorder _recorder = ref.read(voiceRecorderProvider);
  late final AppLifecycleListener _lifecycle =
      AppLifecycleListener(onHide: _finish);

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void didUpdateWidget(VoiceComposer old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) _note = null;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    if (_phase == _Phase.recording || _phase == _Phase.starting) {
      unawaited(_recorder.discard().catchError((Object _) {}));
    }
    super.dispose();
  }

  void _say(String text) {
    if (mounted) setState(() => _note = text);
  }

  Future<void> _down() async {
    final l = AppLocalizations.of(context);
    if (!widget.open) return _say(l.voiceLocked);
    if (_phase == _Phase.recording) return _finish();
    if (_phase != _Phase.idle || widget.sending) return;
    setState(() {
      _phase = _Phase.starting;
      _note = null;
    });
    _pressed = DateTime.now();
    _finishEarly = false;
    try {
      await ref.read(voicePlaybackProvider.notifier).stop();
      final access = await _recorder.access();
      if (!mounted) return;
      if (access != MicrophoneAccess.allowed) {
        setState(() => _phase = _Phase.idle);
        return _say(access == MicrophoneAccess.justAllowed
            ? l.voiceReady
            : l.voiceNoMicrophone);
      }
      await _recorder.start();
      if (!mounted) return unawaited(_recorder.discard());
      unawaited(HapticFeedback.mediumImpact());
      setState(() {
        _phase = _Phase.recording;
        _seconds = 0;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => _seconds++);
        if (_seconds >= voiceLimit.inSeconds) _finish();
      });
      if (_finishEarly) await _finish();
    } catch (_) {
      _timer?.cancel();
      if (mounted) setState(() => _phase = _Phase.idle);
      _say(l.voiceNotRecorded);
    }
  }

  void _up() {
    final pressed = _pressed;
    _pressed = null;
    if (pressed == null || DateTime.now().difference(pressed) < _tap) return;
    _finishEarly = true;
    _finish();
  }

  Future<void> _finish() async {
    if (_phase != _Phase.recording) return;
    final l = AppLocalizations.of(context);
    _timer?.cancel();
    _pressed = null;
    final seconds = _seconds;
    setState(() => _phase = _Phase.starting);
    Uint8List? audio;
    try {
      audio = await _recorder.stop();
    } catch (_) {
      // Told below.
    }
    if (!mounted) return;
    final kept = audio != null && audio.isNotEmpty && seconds >= 1;
    setState(() {
      _draft = kept ? audio : null;
      _phase = kept ? _Phase.draft : _Phase.idle;
    });
    if (!kept) _say(seconds < 1 ? l.voiceTooShort : l.voiceNotRecorded);
  }

  Future<void> _clear() async {
    final playback = ref.read(voicePlaybackProvider.notifier);
    await playback.stop();
    playback.forget(_draftId);
    if (mounted) {
      setState(() {
        _draft = null;
        _phase = _Phase.idle;
      });
    }
  }

  Future<void> _send() async {
    final draft = _draft;
    if (draft == null || widget.sending) return;
    await ref.read(voicePlaybackProvider.notifier).stop();
    if (await widget.onSendVoice(draft) && mounted) await _clear();
  }

  @override
  Widget build(BuildContext context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_note case final note?)
              Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Semantics(
                      liveRegion: true,
                      child: Text(note,
                          style: const TextStyle(
                              color: NoxPalette.muted, height: 1.35)))),
            _composer(context),
          ]);

  Widget _composer(BuildContext context) {
    // Both live as long as the composer does.
    ref.watch(voiceRecorderProvider);
    ref.watch(voicePlaybackProvider.select((_) => null));
    final l = AppLocalizations.of(context);
    final style = NoxType.style(600, size: 16, color: NoxPalette.text);
    final recording = _phase == _Phase.recording;
    if (_phase == _Phase.draft) {
      return NoxComposer(
          controller: widget.controller,
          hint: widget.hint,
          sending: widget.sending,
          enabled: true,
          onSend: _send,
          field: DefaultTextStyle(
              style: style,
              child: Row(children: [
                IconButton(
                    tooltip: l.voiceDelete,
                    onPressed: widget.sending ? null : _clear,
                    icon: const Icon(Icons.delete_outline_rounded)),
                Expanded(
                    child: VoicePlayerRow(
                        id: _draftId,
                        seconds: _seconds,
                        load: () async => _draft!)),
              ])));
    }
    return NoxComposer(
        controller: widget.controller,
        hint: widget.hint,
        maxLength: widget.maxLength,
        sending: widget.sending,
        enabled: true,
        onChanged: widget.onChanged,
        onSend: widget.onSend,
        field: recording
            ? Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
                child: Row(children: [
                  const Icon(Icons.circle, size: 12, color: NoxPalette.danger),
                  const SizedBox(width: 10),
                  DefaultTextStyle(style: style, child: VoiceClock(_seconds)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(_pressed == null ? l.voiceFree : l.voiceHeld,
                          style: const TextStyle(color: NoxPalette.muted))),
                ]))
            : null,
        action: widget.controller.text.trim().isEmpty && !widget.sending
            ? Semantics(
                button: true,
                label: recording ? l.voiceStop : l.voiceRecord,
                onTap: () {
                  _down();
                  _up();
                },
                child: Listener(
                    key: const ValueKey('voice-button'),
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (_) => _down(),
                    onPointerUp: (_) => setState(_up),
                    onPointerCancel: (_) => setState(_up),
                    child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: recording
                                ? NoxPalette.danger
                                : widget.open
                                    ? NoxPalette.lilac
                                    : NoxPalette.line),
                        child: Icon(
                            recording
                                ? Icons.stop_rounded
                                : Icons.mic_none_rounded,
                            size: 26,
                            color: widget.open
                                ? NoxPalette.ground
                                : NoxPalette.muted))))
            : null);
  }
}
