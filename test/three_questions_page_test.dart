import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/three_questions_controller.dart';
import 'package:nox/features/discovery/presentation/three_questions_page.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/discovery/domain/discovery_session_repository.dart';
import 'package:nox/features/discovery/domain/discovery_answer.dart';
import 'package:nox/features/discovery/domain/discovery_answer_repository.dart';
import 'package:nox/features/discovery/domain/discovery_question_answer_state.dart';
import 'package:nox/features/discovery/domain/discovery_question_pool.dart';
import 'package:nox/features/safety/application/safety_controller.dart';
import 'package:nox/features/safety/domain/safety_repository.dart';

DiscoverySession session(
        {String other = 'b',
        int index = 0,
        DiscoverySessionStatus status = DiscoverySessionStatus.questions}) =>
    DiscoverySession(
        id: DiscoverySession.idFor('a', other),
        userAUid: 'a',
        userBUid: other,
        status: status,
        questionIds: const ['character_001', 'lifestyle_001', 'connection_001'],
        currentQuestionIndex: index,
        userAWantsReveal: false,
        userBWantsReveal: false,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026));

class Answers implements DiscoveryAnswerRepository {
  final values = <String, DiscoveryAnswer>{};
  int writes = 0, reads = 0;
  Completer<void>? pending;
  bool fail = false;
  String key(String s, String q, String u) => '$s/$q/$u';
  void seed(DiscoverySession s, String u, String text) {
    final q = s.questionIds[s.currentQuestionIndex];
    values[key(s.id, q, u)] = DiscoveryAnswer(
        sessionId: s.id,
        questionId: q,
        userUid: u,
        text: text,
        createdAt: DateTime(2026));
  }

  @override
  Future<DiscoveryAnswer?> getOwnAnswer(
      {required String sessionId,
      required String questionId,
      required String userUid}) async {
    reads++;
    return values[key(sessionId, questionId, userUid)];
  }

  @override
  Future<DiscoveryQuestionAnswerState> getQuestionAnswerState(
      {required DiscoverySession session,
      required String userUid,
      required String questionId}) async {
    final own = await getOwnAnswer(
        sessionId: session.id, questionId: questionId, userUid: userUid);
    final other = own == null
        ? null
        : await getOwnAnswer(
            sessionId: session.id,
            questionId: questionId,
            userUid: userUid == session.userAUid
                ? session.userBUid
                : session.userAUid);
    return DiscoveryQuestionAnswerState(ownAnswer: own, otherAnswer: other);
  }

  @override
  Future<DiscoveryAnswer> submitAnswer(
      {required DiscoverySession session,
      required String userUid,
      required String questionId,
      required String text}) async {
    writes++;
    await pending?.future;
    if (fail) throw const DiscoveryAnswerFailure('saveFailed');
    final k = key(session.id, questionId, userUid);
    if (values.containsKey(k))
      throw const DiscoveryAnswerFailure('alreadyAnswered');
    return values[k] = DiscoveryAnswer(
        sessionId: session.id,
        questionId: questionId,
        userUid: userUid,
        text: text,
        createdAt: DateTime(2026));
  }
}

class Sessions implements DiscoverySessionRepository {
  @override
  Stream<DiscoverySession?> watchSession(String a, String b) async* {
    yield values[DiscoverySession.idFor(a, b)];
  }

  @override
  Future<List<DiscoverySession>> getSessionsForUser(String uid) async =>
      values.values
          .where((s) => s.userAUid == uid || s.userBUid == uid)
          .toList();
  Sessions(this.answers);
  final Answers answers;
  final values = <String, DiscoverySession>{};
  int advances = 0, creates = 0, reads = 0;
  bool fail = false;
  @override
  Future<DiscoverySession?> getSession(String a, String b) async {
    reads++;
    if (fail) throw const DiscoverySessionFailure('loadFailed');
    return values[DiscoverySession.idFor(a, b)];
  }

  @override
  Future<DiscoverySession> createSessionIfNeeded(String a, String b,
      {Set<String> recentlyUsedQuestionIds = const {}}) async {
    creates++;
    throw StateError('must not create');
  }

  @override
  Future<DiscoverySession> advanceQuestion(
      {required DiscoverySession session, required String userUid}) async {
    final current = values[session.id]!;
    final state = await answers.getQuestionAnswerState(
        session: current,
        userUid: userUid,
        questionId: current.questionIds[current.currentQuestionIndex]);
    if (!state.areBothAnswered ||
        current.currentQuestionIndex != session.currentQuestionIndex)
      throw const DiscoverySessionFailure('staleSession');
    advances++;
    return values[session.id] = DiscoverySession(
        id: current.id,
        userAUid: current.userAUid,
        userBUid: current.userBUid,
        status: current.currentQuestionIndex == 2
            ? DiscoverySessionStatus.hiddenChat
            : DiscoverySessionStatus.questions,
        questionIds: current.questionIds,
        currentQuestionIndex: current.currentQuestionIndex == 2
            ? 2
            : current.currentQuestionIndex + 1,
        userAWantsReveal: false,
        userBWantsReveal: false,
        createdAt: current.createdAt,
        updatedAt: current.updatedAt);
  }
}

class Safety implements SafetyRepository {
  bool blocked = false, denied = false;
  @override
  Future<Set<String>> getBlockedUserIds(String uid) async {
    if (denied) throw const SafetyFailure('loadFailed');
    return blocked ? {'b'} : <String>{};
  }

  @override
  Future<bool> isBlocked(String a, String b) async {
    if (denied)
      throw FirebaseException(
          plugin: 'cloud_firestore', code: 'permission-denied');
    return blocked;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Auth extends AuthController {
  Auth(this.uid);
  final String uid;
  @override
  AuthState build() => AuthState.authenticated(
      AuthUser(id: uid, email: null, emailVerified: true));
}

const key = (sessionId: 'a_b', userAUid: 'a', userBUid: 'b', userUid: 'a');

class Fixture {
  final answers = Answers();
  final safety = Safety();
  late final sessions = Sessions(answers)..values['a_b'] = session();
  ProviderContainer container({bool listen = true}) {
    final c = ProviderContainer(overrides: [
      discoverySessionRepositoryProvider.overrideWithValue(sessions),
      discoveryAnswerRepositoryProvider.overrideWithValue(answers),
      safetyRepositoryProvider.overrideWithValue(safety)
    ]);
    addTearDown(c.dispose);
    if (listen) c.listen(threeQuestionsProvider(key), (_, __) {});
    return c;
  }

  Future<void> open(WidgetTester t,
      {String uid = 'a', String other = 'b', bool keyboard = false}) async {
    await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => Auth(uid)),
          discoverySessionRepositoryProvider.overrideWithValue(sessions),
          discoveryAnswerRepositoryProvider.overrideWithValue(answers),
          safetyRepositoryProvider.overrideWithValue(safety)
        ],
        child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('tr'),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(keyboard ? 2 : 1),
                    viewInsets: EdgeInsets.only(bottom: keyboard ? 200 : 0)),
                child: child!),
            home: ThreeQuestionsPage(
                sessionId: DiscoverySession.idFor('a', other),
                userAUid: 'a',
                userBUid: other))));
    await t.pumpAndSettle();
  }
}

Future<void> tap(WidgetTester t, String text) async {
  await t.pumpAndSettle();
  final f = find.text(text);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
      'application route opens existing session with participant parameters',
      (t) async {
    final f = Fixture();
    final c = ProviderContainer(overrides: [
      authControllerProvider.overrideWith(() => Auth('a')),
      profileCompletionProvider.overrideWith((_) async => true),
      discoverySessionRepositoryProvider.overrideWithValue(f.sessions),
      discoveryAnswerRepositoryProvider.overrideWithValue(f.answers),
      safetyRepositoryProvider.overrideWithValue(f.safety),
    ]);
    addTearDown(c.dispose);
    await c.read(profileCompletionProvider.future);
    final router = c.read(appRouterProvider);
    router.go('/discovery/sessions/a_b/questions?userA=a&userB=b');
    await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('tr'),
            routerConfig: router)));
    await t.pumpAndSettle();
    expect(find.byType(ThreeQuestionsPage), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(f.sessions.creates, 0);
  });
  testWidgets(
      'same three bank questions for both participants; no automatic session',
      (t) async {
    final f = Fixture();
    for (final uid in ['a', 'b']) {
      await f.open(t, uid: uid);
      for (final id in session().questionIds) {
        expect(
            find.text(discoveryQuestionPool.questions
                .firstWhere((q) => q.id == id)
                .text),
            findsOneWidget);
      }
    }
    expect(f.sessions.creates, 0);
  });
  testWidgets(
      'private answer hidden until submission, explicit advance through hiddenChat',
      (t) async {
    final f = Fixture();
    await f.open(t);
    for (var i = 0; i < 3; i++) {
      final s = f.sessions.values['a_b']!;
      f.answers.seed(s, 'b', 'secret $i');
      expect(find.textContaining('secret $i'), findsNothing);
      await t.enterText(find.byType(TextField), 'mine $i');
      await tap(t, 'Cevabı Gönder');
      expect(find.text('Senin cevabın: mine $i'), findsOneWidget);
      expect(find.text('Karşı tarafın cevabı: secret $i'), findsOneWidget);
      expect(f.sessions.advances, i);
      await tap(t, 'Devam Et');
    }
    expect(f.sessions.values['a_b']!.status, DiscoverySessionStatus.hiddenChat);
    expect(find.text('Üç soru tamamlandı.'), findsOneWidget);
  });
  testWidgets('validation, waiting, refresh, and persisted resume', (t) async {
    final f = Fixture();
    await f.open(t);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'x' * 301);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'answer');
    await tap(t, 'Cevabı Gönder');
    expect(find.text('Karşı tarafın cevabı bekleniyor.'), findsOneWidget);
    expect(find.text('Devam Et'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await f.open(t);
    expect(find.text('Karşı tarafın cevabı bekleniyor.'), findsOneWidget);
    f.answers.seed(f.sessions.values['a_b']!, 'b', 'other');
    await tap(t, 'Yenile');
    await tap(t, 'Devam Et');
    await t.pumpWidget(const SizedBox());
    await f.open(t);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.textContaining('other'), findsNothing);
  });
  test('duplicates, invalid answers and incomplete advancement cannot write',
      () async {
    final f = Fixture();
    final c = f.container();
    await c.read(threeQuestionsProvider(key).future);
    final controller = c.read(threeQuestionsProvider(key).notifier);
    await controller.submit(' ');
    await controller.submit('x' * 301);
    await controller.advance();
    expect(f.answers.writes, 0);
    expect(f.sessions.advances, 0);
    f.answers.pending = Completer<void>();
    final first = controller.submit('valid');
    await Future<void>.delayed(Duration.zero);
    await controller.submit('duplicate');
    expect(f.answers.writes, 1);
    expect(c.read(threeQuestionsProvider(key)).requireValue.busy, isTrue);
    f.answers.pending!.complete();
    await first;
    await controller.submit('again');
    expect(f.answers.writes, 1);
  });
  test('closed blocked forbidden missing and permission failure fail closed',
      () async {
    for (final kind in [
      'closed',
      'blocked',
      'forbidden',
      'missing',
      'denied'
    ]) {
      final f = Fixture();
      if (kind == 'closed')
        f.sessions.values['a_b'] =
            session(status: DiscoverySessionStatus.closed);
      if (kind == 'blocked') f.safety.blocked = true;
      if (kind == 'missing') f.sessions.values.clear();
      if (kind == 'denied') f.safety.denied = true;
      final c = f.container(listen: false);
      final selected = kind == 'forbidden'
          ? (
              sessionId: 'a_b',
              userAUid: 'a',
              userBUid: 'b',
              userUid: 'outsider'
            )
          : key;
      final sub = c.listen(threeQuestionsProvider(selected), (_, __) {});
      final state = await c.read(threeQuestionsProvider(selected).future);
      expect(
          state.phase,
          switch (kind) {
            'closed' => QuestionsPhase.closed,
            'blocked' => QuestionsPhase.blocked,
            'forbidden' => QuestionsPhase.forbidden,
            'missing' => QuestionsPhase.empty,
            _ => QuestionsPhase.error
          });
      await c.read(threeQuestionsProvider(selected).notifier).submit('unsafe');
      expect(f.answers.writes, 0);
      expect(f.answers.reads, 0);
      if (kind == 'denied') expect(state.error, 'accessCheckFailed');
      sub.close();
    }
  });
  test('access rechecked before write; load and save errors can retry',
      () async {
    final f = Fixture();
    f.sessions.fail = true;
    final c = f.container();
    expect((await c.read(threeQuestionsProvider(key).future)).phase,
        QuestionsPhase.error);
    f.sessions.fail = false;
    final controller = c.read(threeQuestionsProvider(key).notifier);
    await controller.refresh();
    f.answers.fail = true;
    await controller.submit('retry');
    expect(c.read(threeQuestionsProvider(key)).requireValue.error,
        'operationFailed');
    f.answers.fail = false;
    await controller.submit('retry');
    expect(f.answers.writes, 2);
    f.safety.blocked = true;
    await controller.advance();
    expect(c.read(threeQuestionsProvider(key)).requireValue.phase,
        QuestionsPhase.blocked);
    expect(f.sessions.advances, 0);
  });
  test(
      'family isolates simultaneous sessions and does not read other before own',
      () async {
    final f = Fixture();
    f.sessions.values['a_c'] = session(other: 'c');
    f.answers.seed(session(), 'b', 'private');
    final c = f.container();
    final a = await c.read(threeQuestionsProvider(key).future);
    expect(a.answers!.otherAnswer, isNull);
    expect(f.answers.reads, 1);
    const second =
        (sessionId: 'a_c', userAUid: 'a', userBUid: 'c', userUid: 'a');
    final sub = c.listen(threeQuestionsProvider(second), (_, __) {});
    await c.read(threeQuestionsProvider(second).future);
    await c.read(threeQuestionsProvider(second).notifier).submit('second only');
    expect(c.read(threeQuestionsProvider(key)).requireValue.answers!.ownAnswer,
        isNull);
    expect(
        c
            .read(threeQuestionsProvider(second))
            .requireValue
            .answers!
            .ownAnswer!
            .sessionId,
        'a_c');
    sub.close();
  });
  testWidgets('dispose during submission is safe', (t) async {
    final f = Fixture();
    await f.open(t);
    f.answers.pending = Completer<void>();
    await t.enterText(find.byType(TextField), 'answer');
    await t.pump();
    await t.ensureVisible(find.text('Cevabı Gönder'));
    await t.tap(find.text('Cevabı Gönder'));
    await t.pump();
    await t.pumpWidget(const SizedBox());
    f.answers.pending!.complete();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
  testWidgets('small viewport, large text and keyboard keep CTA scrollable',
      (t) async {
    t.view.physicalSize = const Size(320, 480);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final f = Fixture();
    await f.open(t, keyboard: true);
    await t.ensureVisible(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'answer');
    await t.ensureVisible(find.text('Cevabı Gönder'));
    expect(t.takeException(), isNull);
    await tap(t, 'Cevabı Gönder');
    expect(f.answers.writes, 1);
    expect(t.takeException(), isNull);
  });
}
