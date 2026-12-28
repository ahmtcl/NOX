import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/domain/discovery_chat_message.dart';
import 'package:nox/features/discovery/domain/discovery_conversation.dart';
import 'package:nox/features/discovery/domain/discovery_conversation_repository.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/voice/application/voice_controller.dart';
import 'package:nox/features/voice/data/voice_api.dart';
import 'package:nox/features/voice/data/voice_device.dart';

import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/features/moderation/application/report_controller.dart';
import 'package:nox/features/moderation/data/report_api.dart';
import 'package:nox/features/moderation/presentation/report_case_page.dart';

import 'hidden_chat_flow_test.dart' as hidden;
import 'reports_test.dart' as reports;

final _audio = Uint8List.fromList([1, 2, 3]);

class FakeRecorder implements VoiceRecorder {
  var answer = MicrophoneAccess.allowed;
  Completer<void>? starting;
  final calls = <String>[];
  @override
  Future<MicrophoneAccess> access() async => answer;
  @override
  Future<void> start() async {
    calls.add('start');
    await starting?.future;
  }

  @override
  Future<Uint8List?> stop() async {
    calls.add('stop');
    return _audio;
  }

  @override
  Future<void> discard() async => calls.add('discard');
  @override
  Future<void> dispose() async {}
}

class FakeSpeaker implements VoiceSpeaker {
  final played = <Uint8List>[];
  void Function(Duration)? at;
  Completer<void>? over;
  bool broken = false;
  @override
  Future<void> play(Uint8List audio, void Function(Duration) onPosition) {
    if (broken) throw StateError('no sound');
    played.add(audio);
    at = onPosition;
    return (over = Completer<void>()).future;
  }

  @override
  Future<void> stop() async {
    if (over?.isCompleted == false) over!.complete();
  }

  @override
  Future<void> dispose() async {}
}

class FakeVoices implements VoiceApi {
  final sent = <Uint8List>[];
  final loaded = <String>[];
  String? fails;
  @override
  Future<DiscoveryChatMessage> send(DiscoveryConversation conversation,
      String senderUid, Uint8List audio) async {
    if (fails case final code?) throw DiscoveryConversationFailure(code);
    sent.add(audio);
    return DiscoveryChatMessage(
        id: 'v${sent.length}',
        conversationId: conversation.id,
        senderUid: senderUid,
        voice: 3,
        createdAt: DateTime(2026, 5, 1));
  }

  @override
  Future<Uint8List> load(VoiceRef voice) async {
    loaded.add('${voice.session}/${voice.id}');
    if (fails case final code?) throw DiscoveryConversationFailure(code);
    return _audio;
  }

  @override
  Future<Uint8List> loadReported(String reportedUid, VoiceRef voice) async {
    loaded.add('$reportedUid:${voice.session}/${voice.id}');
    return _audio;
  }
}

void main() {
  late hidden.Fixture f;
  late FakeRecorder recorder;
  late FakeSpeaker speaker;
  late FakeVoices voices;
  final mic = find.byKey(const ValueKey('voice-button'));
  setUp(() {
    f = hidden.Fixture();
    recorder = FakeRecorder();
    speaker = FakeSpeaker();
    voices = FakeVoices();
  });
  Future<void> open(WidgetTester t,
      {bool revealed = true, bool large = false}) async {
    if (revealed) {
      f.sessions.values['a_b'] =
          hidden.session(status: DiscoverySessionStatus.revealed);
    }
    await f.open(t, keyboard: large, extra: <Override>[
      voiceRecorderProvider.overrideWith((_) => recorder),
      voiceSpeakerProvider.overrideWith((_) => speaker),
      voiceApiProvider.overrideWithValue(voices),
    ]);
  }

  /// Presses for [real] on the clock, and [seconds] on the counter.
  Future<void> hold(WidgetTester t, int seconds) async {
    final finger = await t.startGesture(t.getCenter(mic));
    await t.pump();
    await t.pump();
    for (var i = 0; i < seconds; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    // Holding is told from tapping by the real time.
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 450)));
    await finger.up();
    await t.pumpAndSettle();
  }

  testWidgets('hold, listen, send', (t) async {
    await open(t);
    await hold(t, 3);
    expect(recorder.calls, ['start', 'stop']);
    expect(voices.sent, isEmpty);
    await t.tap(find.byTooltip('Sesli mesajı dinle, 3 saniye'));
    await t.pump();
    await t.pump();
    expect(speaker.played, [_audio]);
    expect(voices.loaded, isEmpty);
    speaker.at!(const Duration(seconds: 2));
    await t.pump();
    expect(find.text('0:02'), findsOneWidget);
    speaker.over!.complete();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Gönder'));
    await t.pumpAndSettle();
    expect(voices.sent, [_audio]);
    expect(mic, findsOneWidget);
    expect(find.byTooltip('Kaydı sil'), findsNothing);
    // It stands in the conversation now and is fetched from the server once.
    for (var i = 0; i < 2; i++) {
      await t.tap(find.byTooltip('Sesli mesajı dinle, 3 saniye'));
      await t.pump();
      await t.pump();
      await t.tap(find.byTooltip('Durdur'));
      await t.pumpAndSettle();
    }
    expect(voices.loaded, ['a_b/v1']);
    expect(speaker.played.length, 3);
  });

  testWidgets('a tap records hands-free until the next, a draft can go',
      (t) async {
    await open(t);
    await t.tap(mic);
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Bitince düğmeye dokun'), findsOneWidget);
    await t.tap(mic);
    await t.pumpAndSettle();
    expect(recorder.calls, ['start', 'stop']);
    await t.tap(find.byTooltip('Kaydı sil'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(voices.sent, isEmpty);
  });

  testWidgets('a minute is the most', (t) async {
    await open(t);
    await t.tap(mic);
    await t.pump();
    for (var i = 0; i < 61; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(recorder.calls, ['start', 'stop']);
    expect(find.text('1:00'), findsOneWidget);
  });

  testWidgets('too short is not kept', (t) async {
    await open(t);
    await hold(t, 0);
    expect(recorder.calls, ['start', 'stop']);
    expect(find.textContaining('Çok kısa'), findsOneWidget);
    expect(find.byTooltip('Kaydı sil'), findsNothing);
  });

  testWidgets('let go before the phone listens', (t) async {
    recorder.starting = Completer();
    await open(t);
    await hold(t, 0);
    recorder.starting!.complete();
    await t.pumpAndSettle();
    expect(recorder.calls, ['start', 'stop']);
  });

  testWidgets('leaving the chat ends a recording', (t) async {
    await open(t);
    await t.tap(mic);
    await t.pump(const Duration(seconds: 2));
    await t.pumpWidget(const SizedBox());
    expect(recorder.calls, ['start', 'discard']);
  });

  testWidgets('without the microphone nothing starts', (t) async {
    recorder.answer = MicrophoneAccess.refused;
    await open(t);
    await t.tap(mic);
    await t.pumpAndSettle();
    expect(find.textContaining('mikrofon izni ver'), findsOneWidget);
    recorder.answer = MicrophoneAccess.justAllowed;
    await t.tap(mic);
    await t.pumpAndSettle();
    expect(find.textContaining('Mikrofon hazır'), findsOneWidget);
    expect(recorder.calls, isEmpty);
  });

  testWidgets('closed until the photos open, then open at once', (t) async {
    await open(t, revealed: false);
    await t.tap(mic);
    await t.pumpAndSettle();
    expect(find.textContaining('karşılıklı açılınca'), findsOneWidget);
    expect(recorder.calls, isEmpty);
    final now = hidden.session(status: DiscoverySessionStatus.revealed);
    f.sessions.values['a_b'] = now;
    f.sessions.changes.add(now);
    await t.pumpAndSettle();
    await t.tap(mic);
    await t.pump(const Duration(seconds: 1));
    expect(recorder.calls, ['start']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a voice that was not sent is kept', (t) async {
    voices.fails = 'tooFast';
    await open(t);
    await hold(t, 2);
    await t.tap(find.byTooltip('Gönder'));
    await t.pumpAndSettle();
    expect(find.textContaining('Çok hızlı'), findsOneWidget);
    voices.fails = 'networkError';
    await t.tap(find.byTooltip('Gönder'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Kaydı sil'), findsOneWidget);
    voices.fails = null;
    await t.tap(find.byTooltip('Gönder'));
    await t.pumpAndSettle();
    expect(voices.sent.length, 1);
  });

  testWidgets('a voice that cannot be opened says so; large text fits',
      (t) async {
    t.view.physicalSize = const Size(320, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    f.conversations.messages['discovery_a_b'] = [
      DiscoveryChatMessage(
          id: 'm1',
          conversationId: 'discovery_a_b',
          senderUid: 'b',
          voice: 42,
          createdAt: DateTime(2026))
    ];
    voices.fails = 'networkError';
    await open(t, large: true);
    final play = find.byTooltip('Sesli mesajı dinle, 42 saniye');
    await t.ensureVisible(play);
    await t.tap(play);
    await t.pumpAndSettle();
    expect(find.text('Ses açılamadı. Tekrar dokun.'), findsOneWidget);
    voices.fails = null;
    await t.ensureVisible(play);
    await t.pumpAndSettle();
    await t.tap(play);
    await t.pump();
    await t.pump();
    expect(speaker.played.length, 1);
    await hold(t, 2);
    expect(t.takeException(), isNull);
  });

  testWidgets('an administrator hears a reported voice', (t) async {
    t.view.physicalSize = const Size(360, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final base = reports.reportCase();
    final reportApi = reports.FakeReports();
    await t.pumpWidget(ProviderScope(
        overrides: [
          voiceSpeakerProvider.overrideWith((_) => speaker),
          voiceApiProvider.overrideWithValue(voices),
          reportApiProvider.overrideWithValue(reportApi),
          reportCaseProvider.overrideWith((_, __) async =>
              ReportCase(uid: 'b', reports: base.reports, reporters: const [
                (
                  name: 'Ada',
                  messages: [
                    (
                      byReported: true,
                      text: '',
                      voice: (ref: (session: 'a_b', id: 'm'), seconds: 9)
                    )
                  ]
                )
              ])),
        ],
        child: const MaterialApp(
            locale: Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ReportCasePage(uid: 'b'))));
    await t.pumpAndSettle();
    final play = find.byTooltip('Sesli mesajı dinle, 9 saniye');
    await t.ensureVisible(play);
    await t.tap(play);
    await t.pump();
    await t.pump();
    expect(voices.loaded, ['b:a_b/m']);
    expect(speaker.played.length, 1);
    await t.pumpWidget(const SizedBox());
  });

  test('a message is written or spoken, never both or neither', () {
    DiscoveryChatMessage make({String text = '', int? voice}) =>
        DiscoveryChatMessage(
            id: 'm',
            conversationId: 'c',
            senderUid: 'a',
            text: text,
            voice: voice);
    expect(make(voice: 5).voice, 5);
    for (final bad in [
      () => make(),
      () => make(text: 'x', voice: 5),
      () => make(voice: 0)
    ]) {
      expect(bad, throwsArgumentError);
    }
  });

  test('talks to the server in its words', () async {
    final calls = <(String, Map<String, dynamic>)>[];
    final api = CallableVoiceApi(invoke: (name, data) async {
      calls.add((name, data));
      return name == 'sendVoice'
          ? {'id': 'm', 'seconds': 4, 'at': 1000}
          : {'audio': base64Encode(_audio)};
    });
    final conversation = DiscoveryConversation(
        id: 'discovery_a_b', sessionId: 'a_b', userAUid: 'a', userBUid: 'b');
    final sent = await api.send(conversation, 'a', _audio);
    expect((sent.id, sent.voice, sent.text), ('m', 4, ''));
    expect(await api.load((session: 'a_b', id: 'm')), _audio);
    expect(await api.loadReported('b', (session: 'a_b', id: 'm')), _audio);
    expect(
        calls.map((c) => c.$1), ['sendVoice', 'getVoice', 'getReportedVoice']);
    expect(calls[0].$2, {'sessionId': 'a_b', 'audio': base64Encode(_audio)});
    expect(calls[1].$2, {'sessionId': 'a_b', 'messageId': 'm'});
    expect(calls[2].$2, {'uid': 'b', 'session': 'a_b', 'id': 'm'});
    final broken = CallableVoiceApi(invoke: (_, __) async => throw 'x');
    expect(
        broken.load((session: 'a_b', id: 'm')),
        throwsA(isA<DiscoveryConversationFailure>()
            .having((e) => e.code, 'code', 'networkError')));
  });
}
