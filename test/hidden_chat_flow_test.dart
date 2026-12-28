import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/domain/anonymous_alias.dart';
import 'package:nox/features/onboarding/application/onboarding_providers.dart';
import 'package:nox/features/onboarding/data/onboarding_completion_store.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/core/widgets/nox_poster.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/discovery/application/hidden_chat_controller.dart';
import 'package:nox/features/discovery/application/discovery_room_controller.dart';
import 'package:nox/features/discovery/application/three_questions_controller.dart';
import 'package:nox/features/discovery/presentation/hidden_chat_page.dart';
import 'package:nox/features/discovery/presentation/discovery_room_page.dart';
import 'package:nox/features/discovery/presentation/three_questions_page.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/discovery/domain/discovery_session_repository.dart';
import 'package:nox/features/discovery/domain/discovery_conversation.dart';
import 'package:nox/features/discovery/domain/discovery_chat_message.dart';
import 'package:nox/features/discovery/domain/discovery_conversation_repository.dart';
import 'package:nox/features/safety/application/safety_controller.dart';
import 'package:nox/features/safety/domain/safety_repository.dart';
import 'three_questions_page_test.dart' as questions;
import 'package:nox/features/discovery/data/profile_reveal_api.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/application/profile_reveal_controller.dart';

DiscoverySession session(
        {String other = 'b',
        DiscoverySessionStatus status = DiscoverySessionStatus.hiddenChat}) =>
    questions.session(
        other: other,
        status: status,
        index: status == DiscoverySessionStatus.questions ? 0 : 2);
const key = (sessionId: 'a_b', userAUid: 'a', userBUid: 'b', userUid: 'a');

class Sessions extends questions.Sessions {
  Sessions(super.answers);
  final changes = StreamController<DiscoverySession?>.broadcast();
  bool denied = false, listingDenied = false, malicious = false;
  @override
  Future<DiscoverySession?> getSession(String a, String b) async {
    if (denied) throw const DiscoverySessionFailure('sessionLoadFailed');
    return super.getSession(a, b);
  }

  @override
  Future<List<DiscoverySession>> getSessionsForUser(String uid) async {
    if (listingDenied)
      throw const DiscoverySessionFailure('backendUnavailable');
    if (malicious) return values.values.toList();
    return super.getSessionsForUser(uid);
  }

  @override
  Stream<DiscoverySession?> watchSession(String a, String b) => changes.stream
      .where((s) => s == null || s.id == DiscoverySession.idFor(a, b));
}

class Safety implements SafetyRepository {
  final blocked = <String>{};
  @override
  Future<Set<String>> getBlockedUserIds(String uid) async => blocked;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Conversations implements DiscoveryConversationRepository {
  final streams = <String, StreamController<List<DiscoveryChatMessage>>>{};
  final messages = <String, List<DiscoveryChatMessage>>{};
  int writes = 0, creates = 0;
  final cursors = <Object?>[];
  Completer<void>? pending;
  bool failSend = false;
  StreamController<List<DiscoveryChatMessage>> live(String id) =>
      streams.putIfAbsent(id, () => StreamController.broadcast());
  DiscoveryChatMessage message(String id, String conversation, String text) =>
      DiscoveryChatMessage(
          id: id,
          conversationId: conversation,
          senderUid: 'a',
          text: text,
          createdAt: DateTime(2026)
              .add(Duration(seconds: messages[conversation]?.length ?? 0)));
  @override
  Future<DiscoveryConversation> createConversationIfNeeded(
      {required DiscoverySession session, required String userUid}) async {
    creates++;
    return DiscoveryConversation(
        id: DiscoveryConversation.idFor(session.id),
        sessionId: session.id,
        userAUid: session.userAUid,
        userBUid: session.userBUid);
  }

  @override
  Future<DiscoveryConversation?> getConversation(
          {required String sessionId, required String userUid}) async =>
      null;
  @override
  Future<DiscoveryChatMessage> sendMessage(
      {required DiscoveryConversation conversation,
      required String senderUid,
      required String text}) async {
    writes++;
    await pending?.future;
    if (failSend) throw const DiscoveryConversationFailure('networkError');
    final m = message('sent$writes', conversation.id, text);
    messages.putIfAbsent(conversation.id, () => []).insert(0, m);
    live(conversation.id).add(messages[conversation.id]!);
    return m;
  }

  @override
  Future<DiscoveryChatMessagePage> getMessages(
      {required String conversationId,
      required String userUid,
      Object? cursor,
      int pageSize = 30}) async {
    cursors.add(cursor);
    final list = messages[conversationId] ?? [];
    return DiscoveryChatMessagePage(
        messages:
            cursor == null ? list.take(1).toList() : list.skip(1).toList(),
        cursor: cursor == null && list.length > 1 ? 'older' : null);
  }

  @override
  Stream<List<DiscoveryChatMessage>> watchMessages(
          {required String conversationId, required String userUid}) =>
      live(conversationId).stream;
}

class CompletedOnboarding implements OnboardingCompletionStore {
  @override
  Future<bool> isCompleted() async => true;
  @override
  Future<void> markCompleted() async {}
}

class Fixture {
  final reveals = Reveals();
  final answers = questions.Answers();
  final safety = Safety();
  final conversations = Conversations();
  late final sessions = Sessions(answers)..values['a_b'] = session();
  ProviderContainer container(
      {String uid = 'a', List<Override> extra = const []}) {
    final c = ProviderContainer(overrides: [
      onboardingCompletionStoreProvider
          .overrideWithValue(CompletedOnboarding()),
      authControllerProvider.overrideWith(() => questions.Auth(uid)),
      profileCompletionProvider.overrideWith((_) async => true),
      discoverySessionRepositoryProvider.overrideWithValue(sessions),
      discoveryAnswerRepositoryProvider.overrideWithValue(answers),
      profileRevealApiProvider.overrideWithValue(reveals),
      safetyRepositoryProvider.overrideWithValue(safety),
      discoveryConversationRepositoryProvider.overrideWithValue(conversations),
      ...extra
    ]);
    addTearDown(c.dispose);
    addTearDown(() => sessions.changes.close());
    addTearDown(() async {
      for (final s in conversations.streams.values) {
        await s.close();
      }
    });
    return c;
  }

  Future<ProviderContainer> open(WidgetTester t,
      {String path = '/discovery/sessions/a_b/hidden-chat?userA=a&userB=b',
      bool keyboard = false,
      List<Override> extra = const []}) async {
    final c = container(extra: extra);
    await c.read(profileCompletionProvider.future);
    final router = c.read(appRouterProvider);
    router.go(path);
    await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('tr'),
            routerConfig: router,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(keyboard ? 2 : 1),
                    viewInsets: EdgeInsets.only(bottom: keyboard ? 200 : 0)),
                child: child!))));
    await t.pumpAndSettle();
    return c;
  }
}

class Reveals implements ProfileRevealApi {
  ProfileRevealState result =
      const ProfileRevealState(requested: false, revealed: false);
  int requests = 0, profiles = 0;
  List<Uint8List> photos = [];
  bool failRequest = false, failProfile = false;
  Completer<ProfileRevealState>? pending;
  void Function()? onRequest;
  @override
  Future<ProfileRevealState> state(String id) async => result;
  @override
  Future<ProfileRevealState> request(String id) async {
    requests++;
    if (failRequest) throw const ProfileRevealFailure('unavailable');
    final next = await (pending?.future ??
        Future.value(
            const ProfileRevealState(requested: true, revealed: false)));
    result = next;
    onRequest?.call();
    return next;
  }

  @override
  Future<RevealedProfile> profile(String id) async {
    profiles++;
    if (failProfile) throw const ProfileRevealFailure('unavailable');
    return RevealedProfile(
        const PublicProfile(
            uid: 'b',
            displayName: 'Deniz',
            age: 28,
            city: 'İstanbul',
            bio: 'Kitap ve müzik'),
        photos);
  }
}

class Unauthenticated extends AuthController {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

Future<void> tap(WidgetTester t, String label) async {
  await t.pumpAndSettle();
  // Send is an icon button, so its name lives in the tooltip.
  final f = label == 'Gönder' ? find.byTooltip(label) : find.text(label);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('room and hidden chat routes preserve authentication guards',
      (t) async {
    final c = ProviderContainer(overrides: [
      authControllerProvider.overrideWith(Unauthenticated.new),
      profileCompletionProvider.overrideWith((_) async => false)
    ]);
    addTearDown(c.dispose);
    await c.read(profileCompletionProvider.future);
    final router = c.read(appRouterProvider);
    for (final path in [
      '/discovery/room',
      '/discovery/sessions/a_b/hidden-chat?userA=a&userB=b'
    ]) {
      router.go(path);
      await t.pumpWidget(UncontrolledProviderScope(
          container: c,
          child: MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      expect(router.routeInformationProvider.value.uri.path, '/auth/login');
    }
  });
  testWidgets('dragging the letters opens the face once', (t) async {
    final f = Fixture();
    f.sessions.values['a_b'] = session(status: DiscoverySessionStatus.revealed);
    f.reveals
      ..result = const ProfileRevealState(requested: true, revealed: true)
      ..photos = [
        base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==')
      ];
    await f.open(t, path: '/discovery/sessions/a_b/reveal?userA=a&userB=b');
    expect(find.byType(NoxPosterWindow), findsOneWidget);
    await t.drag(find.byType(Slider), const Offset(200, 0));
    await t.pump();
    final half = t.widget<Slider>(find.byType(Slider)).value;
    expect(half, greaterThan(0));
    await t.ensureVisible(find.text('Hemen Aç'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hemen Aç'));
    await t.pumpAndSettle();
    expect(find.byType(NoxPosterWindow), findsNothing);
    expect(find.byType(Slider), findsNothing);
    expect(find.text('Sohbete Devam Et'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'room empty state and hidden chat send validation do not create sessions',
      (t) async {
    final f = Fixture();
    final arrow = find.ancestor(
        of: find.byIcon(Icons.arrow_forward_rounded),
        matching: find.byType(IconButton));
    f.sessions.values.clear();
    await f.open(t, path: '/discovery/room');
    expect(find.text('Henüz keşif oturumu yok.'), findsOneWidget);
    expect(f.sessions.creates, 0);
    await t.pumpWidget(const SizedBox());
    f.sessions.values['a_b'] = session();
    await f.open(t);
    // Without words there is a microphone instead.
    expect(arrow, findsNothing);
    await t.enterText(find.byType(TextField), 'x' * 1001);
    await t.pumpAndSettle();
    expect(t.widget<IconButton>(arrow).onPressed, isNull);
    expect(f.conversations.writes, 0);
  });
  test('realtime permission failure terminates and removes stored messages',
      () async {
    final f = Fixture();
    final c = f.container();
    c.listen(hiddenChatProvider(key), (_, __) {});
    await c.read(hiddenChatProvider(key).future);
    await c.read(hiddenChatProvider(key).notifier).send('stored');
    f.conversations
        .live('discovery_a_b')
        .addError(const DiscoveryConversationFailure('messageLoadFailed'));
    await Future<void>.delayed(Duration.zero);
    expect(c.read(hiddenChatProvider(key)).hasError, isTrue);
    expect(
        await c.read(hiddenChatProvider(key).notifier).send('unsafe'), isFalse);
    expect(f.conversations.writes, 1);
  });
  testWidgets(
      'hidden chat renders anonymous persisted messages and realtime, pagination',
      (t) async {
    final f = Fixture();
    const id = 'discovery_a_b';
    f.conversations.messages[id] = [
      f.conversations.message('new', id, 'latest'),
      f.conversations.message('old', id, 'history')
    ];
    await f.open(t);
    expect(find.text('latest'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.textContaining('a_b'), findsNothing);
    await tap(t, 'Önceki mesajlar');
    expect(find.text('history'), findsOneWidget);
    expect(f.conversations.cursors, [null, 'older']);
    f.conversations
        .live(id)
        .add([f.conversations.message('remote', id, 'live')]);
    await t.pumpAndSettle();
    expect(find.text('live'), findsOneWidget);
    expect(find.text('history'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'sent');
    await tap(t, 'Gönder');
    expect(f.conversations.writes, 1);
    expect(find.text('sent'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await f.open(t);
    expect(find.text('sent'), findsOneWidget);
  });
  test(
      'empty, 1001 characters and duplicate sends are rejected; max 1000 accepted',
      () async {
    final f = Fixture();
    final c = f.container();
    c.listen(hiddenChatProvider(key), (_, __) {});
    await c.read(hiddenChatProvider(key).future);
    final controller = c.read(hiddenChatProvider(key).notifier);
    expect(await controller.send(' '), isFalse);
    expect(await controller.send('x' * 1001), isFalse);
    expect(f.conversations.writes, 0);
    f.conversations.pending = Completer<void>();
    final first = controller.send('x' * 1000);
    await Future<void>.delayed(Duration.zero);
    expect(await controller.send('duplicate'), isFalse);
    expect(f.conversations.writes, 1);
    f.conversations.pending!.complete();
    expect(await first, isTrue);
    expect(
        c
            .read(hiddenChatProvider(key))
            .requireValue
            .messages
            .single
            .text
            .length,
        1000);
  });
  test(
      'session families isolate messages and validate incoming conversation IDs',
      () async {
    final f = Fixture();
    f.sessions.values['a_c'] = session(other: 'c');
    final c = f.container();
    c.listen(hiddenChatProvider(key), (_, __) {});
    await c.read(hiddenChatProvider(key).future);
    const second =
        (sessionId: 'a_c', userAUid: 'a', userBUid: 'c', userUid: 'a');
    c.listen(hiddenChatProvider(second), (_, __) {});
    await c.read(hiddenChatProvider(second).future);
    await c.read(hiddenChatProvider(second).notifier).send('only second');
    expect(c.read(hiddenChatProvider(key)).requireValue.messages, isEmpty);
    f.conversations
        .live('discovery_a_b')
        .add([f.conversations.message('bad', 'discovery_a_c', 'leak')]);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(hiddenChatProvider(key)).hasError, isTrue);
  });
  for (final entry in {
    'closed': DiscoverySessionStatus.closed,
    'questions': DiscoverySessionStatus.questions
  }.entries) {
    testWidgets(
        '${entry.key} hidden chat access does not create or load messages',
        (t) async {
      final f = Fixture();
      f.sessions.values['a_b'] = session(status: entry.value);
      await f.open(t);
      expect(find.byType(TextField), findsNothing);
      expect(f.conversations.creates, 0);
      expect(
          find.text(entry.key == 'closed'
              ? 'Oturum kapalı.'
              : 'Üç Soru henüz tamamlanmadı.'),
          findsOneWidget);
    });
  }
  test('blocked, outsider and reverse-rule errors deny all operations',
      () async {
    for (final kind in ['blocked', 'outsider', 'reverse']) {
      final f = Fixture();
      if (kind == 'blocked') f.safety.blocked.add('b');
      if (kind == 'reverse') f.sessions.denied = true;
      final c = f.container();
      final selected = kind == 'outsider'
          ? (sessionId: 'a_b', userAUid: 'a', userBUid: 'b', userUid: 'x')
          : key;
      c.listen(hiddenChatProvider(selected), (_, __) {});
      await expectLater(c.read(hiddenChatProvider(selected).future),
          throwsA(isA<Exception>()));
      expect(f.conversations.creates, 0);
      expect(await c.read(hiddenChatProvider(selected).notifier).send('unsafe'),
          isFalse);
      expect(f.conversations.writes, 0);
    }
  });
  testWidgets(
      'revealed stays anonymous and live closure removes messages/composer',
      (t) async {
    final f = Fixture();
    f.sessions.values['a_b'] = session(status: DiscoverySessionStatus.revealed);
    f.conversations.messages['discovery_a_b'] = [
      f.conversations.message('m', 'discovery_a_b', 'private')
    ];
    await f.open(t);
    expect(find.text('private'), findsOneWidget);
    f.sessions.values['a_b'] = session(status: DiscoverySessionStatus.closed);
    f.sessions.changes.add(f.sessions.values['a_b']);
    await t.pumpAndSettle();
    expect(find.text('private'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Oturum kapalı.'), findsOneWidget);
  });
  testWidgets(
      'room uses anonymous cards for own multiple sessions and status routes',
      (t) async {
    final f = Fixture();
    f.sessions.values['a_c'] =
        session(other: 'c', status: DiscoverySessionStatus.questions);
    f.sessions.values['a_d'] =
        session(other: 'd', status: DiscoverySessionStatus.closed);
    await f.open(t, path: '/discovery/room');
    expect(find.byType(DiscoveryRoomPage), findsOneWidget);
    expect(find.text(anonymousAlias('b')), findsOneWidget);
    expect(find.text(anonymousAlias('c')), findsOneWidget);
    expect(find.text(anonymousAlias('d')), findsOneWidget);
    expect(find.text('Devam Et'), findsNWidgets(2));
    expect(find.text('Oturum kapalı'), findsOneWidget);
    expect(discoverySessionLocation(f.sessions.values['a_c']!),
        contains('/questions'));
    expect(discoverySessionLocation(f.sessions.values['a_b']!),
        contains('/hidden-chat'));
    expect(f.sessions.creates, 0);
  });
  testWidgets(
      'room reports backend failure and supports retry without fake sessions',
      (t) async {
    final f = Fixture();
    f.sessions.listingDenied = true;
    await f.open(t, path: '/discovery/room');
    expect(
        find.text('Oturum listeleme için güvenli sunucu bağlantısı gerekiyor.'),
        findsOneWidget);
    expect(find.text(anonymousAlias('b')), findsNothing);
    f.sessions.listingDenied = false;
    await tap(t, 'Tekrar dene');
    expect(find.text(anonymousAlias('b')), findsOneWidget);
  });
  test('room refuses a repository response containing third party session',
      () async {
    final f = Fixture();
    f.sessions.malicious = true;
    final c = f.container();
    await expectLater(c.read(discoveryRoomProvider('x').future),
        throwsA(isA<DiscoverySessionFailure>()));
  });
  test('send network error retains state for explicit retry', () async {
    final f = Fixture();
    final c = f.container();
    c.listen(hiddenChatProvider(key), (_, __) {});
    await c.read(hiddenChatProvider(key).future);
    f.conversations.failSend = true;
    final controller = c.read(hiddenChatProvider(key).notifier);
    expect(await controller.send('draft'), isFalse);
    expect(c.read(hiddenChatProvider(key)).requireValue.error, 'sendFailed');
    f.conversations.failSend = false;
    expect(await controller.send('draft'), isTrue);
    expect(f.conversations.writes, 2);
  });
  test(
      'access rechecked on send and stream permission errors clear cached messages',
      () async {
    final f = Fixture();
    final c = f.container();
    c.listen(hiddenChatProvider(key), (_, __) {});
    await c.read(hiddenChatProvider(key).future);
    f.safety.blocked.add('b');
    expect(await c.read(hiddenChatProvider(key).notifier).send('blocked'),
        isFalse);
    expect(f.conversations.writes, 0);
    expect(c.read(hiddenChatProvider(key)).hasError, isTrue);
  });
  testWidgets('dispose during send is safe', (t) async {
    final f = Fixture();
    final c = await f.open(t);
    f.conversations.pending = Completer<void>();
    final send = c.read(hiddenChatProvider(key).notifier).send('pending');
    await t.pump();
    await t.pumpWidget(const SizedBox());
    await t.pump();
    f.conversations.pending!.complete();
    await send;
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
  testWidgets('third question completion links to real hidden chat route',
      (t) async {
    final f = Fixture();
    f.sessions.values['a_b'] = questions.session(index: 2);
    f.answers.seed(f.sessions.values['a_b']!, 'a', 'own');
    f.answers.seed(f.sessions.values['a_b']!, 'b', 'other');
    await f.open(t, path: '/discovery/sessions/a_b/questions?userA=a&userB=b');
    expect(find.byType(ThreeQuestionsPage), findsOneWidget);
    await tap(t, 'Devam Et');
    await tap(t, 'Gizli Sohbete Geç');
    expect(find.byType(HiddenChatPage), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });
  testWidgets('small viewport large text keyboard composer can scroll to send',
      (t) async {
    t.view.physicalSize = const Size(320, 480);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final f = Fixture();
    await f.open(t, keyboard: true);
    await t.ensureVisible(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'message');
    await tap(t, 'Gönder');
    expect(f.conversations.writes, 1);
    expect(t.takeException(), isNull);
  });
}
