import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/application/three_questions_controller.dart';
import 'package:nox/features/discovery/application/hidden_chat_controller.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/discovery/domain/discovery_session_repository.dart';
import 'package:nox/features/discovery/domain/discovery_repository.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/presentation/three_questions_page.dart';
import 'package:nox/features/discovery/presentation/hidden_chat_page.dart';
import 'package:nox/features/match/application/match_controller.dart';
import 'package:nox/features/match/domain/match.dart';
import 'package:nox/features/match/domain/match_repository.dart';
import 'package:nox/features/match/presentation/match_page.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/safety/application/safety_controller.dart';
import 'three_questions_page_test.dart' as questions;
import 'hidden_chat_flow_test.dart' as hidden;

class Starts extends hidden.Sessions {
  Starts() : super(questions.Answers());
  int calls = 0;
  bool startDenied = false;
  Completer<DiscoverySession>? pending;
  @override
  Stream<DiscoverySession?> watchSession(String a, String b) async* {
    yield values['a_b'];
    yield* super.watchSession(a, b);
  }

  @override
  Future<DiscoverySession> createSessionIfNeeded(String a, String b,
      {Set<String> recentlyUsedQuestionIds = const {}}) async {
    calls++;
    expect({a, b}, {'a', 'b'});
    if (startDenied) throw const DiscoverySessionFailure('accessDenied');
    return pending?.future ?? values['a_b']!;
  }
}

class Matches implements MatchRepository {
  @override
  Future<List<NoxMatch>> getMatches(String uid) async =>
      const [NoxMatch(userAUid: 'a', userBUid: 'b')];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class Profiles implements DiscoveryRepository {
  @override
  Future<Map<String, PublicProfile>> getPublicProfilesByIds(
          Set<String> ids) async =>
      {'b': const PublicProfile(uid: 'b', displayName: 'Deniz')};
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<ProviderContainer> open(WidgetTester t, Starts sessions) async {
  final chats = hidden.Conversations();
  final c = ProviderContainer(overrides: [
    authControllerProvider.overrideWith(() => questions.Auth('a')),
    profileCompletionProvider.overrideWith((_) async => true),
    matchRepositoryProvider.overrideWithValue(Matches()),
    discoveryRepositoryProvider.overrideWithValue(Profiles()),
    discoverySessionRepositoryProvider.overrideWithValue(sessions),
    discoveryAnswerRepositoryProvider.overrideWithValue(questions.Answers()),
    discoveryConversationRepositoryProvider.overrideWithValue(chats),
    safetyRepositoryProvider.overrideWithValue(hidden.Safety()),
  ]);
  addTearDown(c.dispose);
  addTearDown(sessions.changes.close);
  addTearDown(() async {
    for (final stream in chats.streams.values) {
      await stream.close();
    }
  });
  await c.read(profileCompletionProvider.future);
  final router = c.read(appRouterProvider);
  router.go('/matches');
  await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales)));
  await t.pumpAndSettle();
  return c;
}

void main() {
  setUp(() =>
      SharedPreferences.setMockInitialValues({'onboarding_completed': true}));
  const labels = {
    DiscoverySessionStatus.questions: 'Sorulara Devam Et',
    DiscoverySessionStatus.hiddenChat: 'Gizli Sohbete Devam Et',
    DiscoverySessionStatus.revealed: 'Sohbete Devam Et',
    DiscoverySessionStatus.closed: 'Oturumu Gör',
  };
  for (final status in DiscoverySessionStatus.values) {
    testWidgets(
        'explicit Match action resumes ${status.name} through existing route',
        (t) async {
      final s = Starts()..values['a_b'] = hidden.session(status: status);
      await open(t, s);
      expect(s.calls, 0);
      // One conversation per match: no second, separate chat is offered.
      expect(find.text('Sohbet aç'), findsNothing);
      await hidden.tap(t, labels[status]!);
      expect(s.calls, 1);
      final target = find.byType(status == DiscoverySessionStatus.questions
          ? ThreeQuestionsPage
          : HiddenChatPage);
      expect(target, findsOneWidget);
      expect(GoRouterState.of(t.element(target)).uri.path,
          '/discovery/sessions/a_b/${status == DiscoverySessionStatus.questions ? 'questions' : 'hidden-chat'}');
      expect(
          find.byType(status == DiscoverySessionStatus.questions
              ? ThreeQuestionsPage
              : HiddenChatPage),
          findsOneWidget);
      if (status == DiscoverySessionStatus.closed) {
        expect(find.text('Oturum kapalı.'), findsOneWidget);
      }
    });
  }
  testWidgets(
      'loading prevents duplicate taps; denied start stays on Match and retries',
      (t) async {
    final s = Starts()
      ..values['a_b'] = hidden.session(status: DiscoverySessionStatus.questions)
      ..pending = Completer();
    await open(t, s);
    await t.tap(find.text('Sorulara Devam Et'));
    await t.pump();
    expect(s.calls, 1);
    expect(
        t
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Açılıyor…'))
            .onPressed,
        isNull);
    s.pending!.completeError(const DiscoverySessionFailure('accessDenied'));
    await t.pumpAndSettle();
    expect(find.byType(MatchPage), findsOneWidget);
    expect(find.text('Keşif oturumu açılamadı. Tekrar deneyebilirsin.'),
        findsOneWidget);
    s.pending = null;
    s.startDenied = true;
    await hidden.tap(t, 'Sorulara Devam Et');
    expect(s.calls, 2);
    expect(find.byType(MatchPage), findsOneWidget);
  });
}
