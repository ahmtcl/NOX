import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../safety/application/safety_controller.dart';
import '../../safety/domain/safety_repository.dart';
import '../data/firestore_discovery_answer_repository.dart';
import '../data/firestore_discovery_session_repository.dart';
import '../domain/discovery_answer.dart';
import '../domain/discovery_answer_repository.dart';
import '../domain/discovery_question_answer_state.dart';
import '../domain/discovery_question_pool.dart';
import '../domain/discovery_session.dart';
import '../domain/discovery_session_repository.dart';

final discoverySessionRepositoryProvider = Provider<DiscoverySessionRepository>(
    (ref) => FirestoreDiscoverySessionRepository());
final discoveryAnswerRepositoryProvider = Provider<DiscoveryAnswerRepository>(
    (ref) => FirestoreDiscoveryAnswerRepository());

typedef ThreeQuestionsKey = ({
  String sessionId,
  String userAUid,
  String userBUid,
  String userUid
});

enum QuestionsPhase {
  ready,
  empty,
  forbidden,
  blocked,
  closed,
  complete,
  error
}

class ThreeQuestionsState {
  const ThreeQuestionsState(this.phase,
      {this.session, this.answers, this.busy = false, this.error});
  final QuestionsPhase phase;
  final DiscoverySession? session;
  final DiscoveryQuestionAnswerState? answers;
  final bool busy;
  final String? error;
}

final threeQuestionsProvider = AsyncNotifierProvider.autoDispose
    .family<ThreeQuestionsController, ThreeQuestionsState, ThreeQuestionsKey>(
        ThreeQuestionsController.new);

class ThreeQuestionsController extends AutoDisposeFamilyAsyncNotifier<
    ThreeQuestionsState, ThreeQuestionsKey> {
  late ThreeQuestionsKey _key;
  bool _busy = false;
  bool _disposed = false;

  @override
  Future<ThreeQuestionsState> build(ThreeQuestionsKey arg) async {
    _key = arg;
    ref.onDispose(() => _disposed = true);
    return _loadSafely();
  }

  Future<ThreeQuestionsState> _loadSafely() async {
    try {
      return await _load();
    } on DiscoverySessionFailure catch (e) {
      return _failure(e.code);
    } on DiscoveryAnswerFailure catch (e) {
      return _failure(e.code);
    } on SafetyFailure {
      return const ThreeQuestionsState(QuestionsPhase.error,
          error: 'accessCheckFailed');
    } on FirebaseException catch (e) {
      return ThreeQuestionsState(QuestionsPhase.error,
          error: e.code == 'permission-denied'
              ? 'accessCheckFailed'
              : 'loadFailed');
    } catch (_) {
      return const ThreeQuestionsState(QuestionsPhase.error);
    }
  }

  ThreeQuestionsState _failure(String code) => ThreeQuestionsState(
        code == 'notParticipant'
            ? QuestionsPhase.forbidden
            : code == 'blocked'
                ? QuestionsPhase.blocked
                : QuestionsPhase.error,
      );

  Future<ThreeQuestionsState> _load() async {
    if (_key.userUid.isEmpty ||
        (_key.userUid != _key.userAUid && _key.userUid != _key.userBUid)) {
      return const ThreeQuestionsState(QuestionsPhase.forbidden);
    }
    try {
      if (_key.sessionId !=
          DiscoverySession.idFor(_key.userAUid, _key.userBUid)) {
        return const ThreeQuestionsState(QuestionsPhase.forbidden);
      }
    } on ArgumentError {
      return const ThreeQuestionsState(QuestionsPhase.forbidden);
    }
    final safety = ref.read(safetyRepositoryProvider);
    // Reverse blocks are enforced on the session read and writes by rules.
    final other = _key.userUid == _key.userAUid ? _key.userBUid : _key.userAUid;
    if ((await safety.getBlockedUserIds(_key.userUid)).contains(other)) {
      return const ThreeQuestionsState(QuestionsPhase.blocked);
    }
    final session = await ref
        .read(discoverySessionRepositoryProvider)
        .getSession(_key.userAUid, _key.userBUid);
    if (session == null) return const ThreeQuestionsState(QuestionsPhase.empty);
    if (session.id != _key.sessionId ||
        {session.userAUid, session.userBUid}
            .difference({_key.userAUid, _key.userBUid}).isNotEmpty) {
      return const ThreeQuestionsState(QuestionsPhase.forbidden);
    }
    if (session.status == DiscoverySessionStatus.closed)
      return const ThreeQuestionsState(QuestionsPhase.closed);
    if (session.status != DiscoverySessionStatus.questions)
      return ThreeQuestionsState(QuestionsPhase.complete, session: session);
    if (session.questionIds
        .any((id) => !discoveryQuestionPool.questions.any((q) => q.id == id))) {
      return const ThreeQuestionsState(QuestionsPhase.error);
    }
    final questionId = session.questionIds[session.currentQuestionIndex];
    final answers = await ref
        .read(discoveryAnswerRepositoryProvider)
        .getQuestionAnswerState(
            session: session, userUid: _key.userUid, questionId: questionId);
    final otherUid =
        session.userAUid == _key.userUid ? session.userBUid : session.userAUid;
    for (final pair in [
      (answers.ownAnswer, _key.userUid),
      (answers.otherAnswer, otherUid)
    ]) {
      final answer = pair.$1;
      if (answer != null &&
          (answer.sessionId != session.id ||
              answer.questionId != questionId ||
              answer.userUid != pair.$2)) {
        return const ThreeQuestionsState(QuestionsPhase.error);
      }
    }
    return ThreeQuestionsState(QuestionsPhase.ready,
        session: session, answers: answers);
  }

  Future<void> refresh() async {
    if (_busy || _disposed) return;
    _busy = true;
    state = const AsyncLoading();
    final next = await _loadSafely();
    if (!_disposed) state = AsyncData(next);
    _busy = false;
  }

  Future<void> submit(String text) => _act(text: text);
  Future<void> advance() => _act();

  Future<void> _act({String? text}) async {
    final current = state.valueOrNull;
    if (_busy || _disposed || current?.phase != QuestionsPhase.ready) return;
    if (text != null &&
        (text.trim().isEmpty ||
            text.trim().length > DiscoveryAnswer.maxLength)) {
      state = AsyncData(ThreeQuestionsState(QuestionsPhase.ready,
          session: current!.session,
          answers: current.answers,
          error: 'invalidAnswer'));
      return;
    }
    _busy = true;
    state = AsyncData(ThreeQuestionsState(QuestionsPhase.ready,
        session: current!.session, answers: current.answers, busy: true));
    try {
      final checked = await _load();
      if (checked.phase != QuestionsPhase.ready) {
        if (!_disposed) state = AsyncData(checked);
        return;
      }
      // A remote participant may have advanced since this form was opened.
      if (checked.session!.currentQuestionIndex !=
          current.session!.currentQuestionIndex) {
        if (!_disposed) state = AsyncData(checked);
        return;
      }
      if (text != null) {
        if (!checked.answers!.hasOwnAnswer) {
          await ref.read(discoveryAnswerRepositoryProvider).submitAnswer(
              session: checked.session!,
              userUid: _key.userUid,
              questionId: checked
                  .session!.questionIds[checked.session!.currentQuestionIndex],
              text: text);
        }
      } else if (checked.answers!.areBothAnswered) {
        await ref
            .read(discoverySessionRepositoryProvider)
            .advanceQuestion(session: checked.session!, userUid: _key.userUid);
      }
      final next = await _loadSafely();
      if (!_disposed) state = AsyncData(next);
    } catch (_) {
      // Re-read to recover persisted answers after an ambiguous write outcome.
      final next = await _loadSafely();
      if (!_disposed)
        state = AsyncData(ThreeQuestionsState(next.phase,
            session: next.session,
            answers: next.answers,
            error: 'operationFailed'));
    } finally {
      _busy = false;
    }
  }
}
