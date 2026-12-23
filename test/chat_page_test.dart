import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/domain/anonymous_alias.dart';
import 'package:nox/app.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/chat/application/chat_controller.dart';
import 'package:nox/features/chat/domain/chat_message.dart';
import 'package:nox/features/chat/domain/chat_repository.dart';
import 'package:nox/features/chat/domain/conversation.dart';
import 'package:nox/features/chat/presentation/chat_page.dart';
import 'package:nox/features/profile/application/profile_completion_provider.dart';
import 'package:nox/features/safety/application/safety_controller.dart';
import 'package:nox/features/safety/domain/safety_repository.dart';
import 'package:nox/features/safety/domain/safety_models.dart';

void main() {
  testWidgets(
      'block confirmation calls existing safety repository and failure keeps chat',
      (tester) async {
    final safety = _Safety()..failBlock = true;
    final l = AppLocalizations(const Locale('tr'));
    await tester.pumpWidget(_pageApp(_FakeChatRepository(), safety: safety));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.discoveryBlock));
    await tester.pumpAndSettle();
    expect(safety.blocks, isEmpty);
    await tester.tap(find.text(l.discoveryBlock));
    await tester.pumpAndSettle();
    expect(safety.blocks.single.blockerUid, 'a');
    expect(safety.blocks.single.blockedUid, 'b');
    expect(find.text(l.safetyFailed), findsOneWidget);
    expect(find.byType(ChatPage), findsOneWidget);
  });

  testWidgets(
      'report selection and optional block use existing safety repository',
      (tester) async {
    final safety = _Safety();
    final l = AppLocalizations(const Locale('tr'));
    await tester.pumpWidget(_pageApp(_FakeChatRepository(), safety: safety));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.discoveryReport));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, l.safetySubmit))
            .onPressed,
        isNull);
    await tester.tap(find.text(l.reportReason(ReportReason.harassment)));
    await tester.pumpAndSettle();
    final toggle = find.byType(SwitchListTile);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    final submit = find.widgetWithText(FilledButton, l.safetySubmit);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(safety.reports.single.reporterUid, 'a');
    expect(safety.reports.single.reportedUid, 'b');
    expect(safety.reports.single.reason, ReportReason.harassment);
    expect(safety.alsoBlock, true);
    expect(find.text(l.safetyReceived), findsOneWidget);
  });
  testWidgets(
      'realtime updates arrive and access failure hides cached history and disables sending',
      (tester) async {
    final live = StreamController<List<ChatMessage>>.broadcast();
    addTearDown(live.close);
    final repository =
        _FakeChatRepository(messages: [_message('history', 'a')], live: live);
    await tester.pumpWidget(_pageApp(repository));
    await tester.pumpAndSettle();
    live.add([_message('live message', 'b')]);
    await tester.pumpAndSettle();
    expect(find.text('live message'), findsOneWidget);
    expect(find.text('history'), findsOneWidget);
    live.addError(const ChatFailure('blocked'));
    await tester.pumpAndSettle();
    expect(find.text('live message'), findsNothing);
    expect(find.text('history'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, false);
    expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('send-message')))
            .onPressed,
        isNull);
    await tester.runAsync(() async {
      await tester.tap(find.text('Tekrar dene'));
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(repository.conversationCalls, 2);
    expect(find.text('history'), findsOneWidget);
  });

  testWidgets('failed send keeps draft and retry restores access',
      (tester) async {
    final repository = _FakeChatRepository()..failSend = true;
    await tester.pumpWidget(_pageApp(repository));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'saved draft');
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'saved draft');
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, false);
    repository.failSend = false;
    await tester.runAsync(() async {
      await tester.tap(find.text('Tekrar dene'));
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();
    expect(repository.sentTexts, ['saved draft']);
  });

  testWidgets(
      'small screen with large text and keyboard keeps composer accessible',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(_pageApp(
        _FakeChatRepository(messages: [_message('long ' * 80, 'b')]),
        textScale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getBottomRight(find.byKey(const ValueKey('send-message'))).dy,
        lessThanOrEqualTo(328));
    await tester.enterText(find.byType(TextField), 'hello');
    expect(tester.takeException(), isNull);
  });

  testWidgets('safety menu is reachable without exposing a profile',
      (tester) async {
    await tester.pumpWidget(_pageApp(_FakeChatRepository()));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    expect(find.text('Engelle'), findsOneWidget);
    expect(find.text(AppLocalizations(const Locale('tr')).discoveryReport),
        findsOneWidget);
    expect(find.text('Deniz'), findsNothing);
  });
  const session = ChatSession(
    userAUid: 'a',
    userBUid: 'b',
    currentUserUid: 'a',
  );
  const args = ChatRouteArgs(session: session, otherUserName: 'Deniz');

  testWidgets('chat route opens for an authenticated user', (tester) async {
    final repository = _FakeChatRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_AuthenticatedAuth.new),
        profileCompletionProvider.overrideWith((_) async => true),
        chatRepositoryProvider.overrideWithValue(repository),
      ],
      child: const NoxApp(),
    ));

    final container =
        ProviderScope.containerOf(tester.element(find.byType(NoxApp)));
    container.read(appRouterProvider).go('/chat', extra: args);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('main-bottom-navigation')), findsNothing);

    expect(find.text(anonymousAlias('b')), findsOneWidget);
    expect(find.text('Deniz'), findsNothing);
  });

  testWidgets('shows loading while the initial conversation is loading',
      (tester) async {
    final repository = _FakeChatRepository(conversationCompleter: Completer());
    await tester.pumpWidget(_pageApp(repository));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repository.conversationCompleter!.complete(_conversation);
  });

  testWidgets('renders loaded own and other messages', (tester) async {
    final repository = _FakeChatRepository(messages: [
      _message('mine', 'a'),
      _message('theirs', 'b'),
    ]);
    await tester.pumpWidget(_pageApp(repository));
    await tester.pumpAndSettle();

    expect(find.text('mine'), findsOneWidget);
    expect(find.text('theirs'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == 'Benim mesajım',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Karşı tarafın mesajı',
      ),
      findsOneWidget,
    );
  });

  testWidgets('sends trimmed composer text and clears the input',
      (tester) async {
    final repository = _FakeChatRepository();
    await tester.pumpWidget(_pageApp(repository));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), ' hello ');
    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pumpAndSettle();

    expect(repository.sentTexts, ['hello']);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
  });

  testWidgets('does not send empty composer text', (tester) async {
    final repository = _FakeChatRepository();
    await tester.pumpWidget(_pageApp(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('send-message')));
    await tester.pump();

    expect(repository.sentTexts, isEmpty);
  });

  testWidgets('shows an error and retries the controller load', (tester) async {
    final repository = _FakeChatRepository(failLoad: true);
    await tester.pumpWidget(_pageApp(repository));
    await tester.pumpAndSettle();
    expect(find.text('Tekrar dene'), findsOneWidget);

    repository.failLoad = false;
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();

    expect(find.text('Henüz mesaj yok.'), findsOneWidget);
    expect(repository.conversationCalls, 2);
  });

  testWidgets('loads older messages from the explicit action', (tester) async {
    final repository = _FakeChatRepository(
      messages: [_message('newer', 'a')],
      firstCursor: Object(),
      olderMessages: [_message('older', 'b')],
    );
    await tester.pumpWidget(_pageApp(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Daha eski mesajları yükle'));
    await tester.pumpAndSettle();

    expect(find.text('older'), findsOneWidget);
  });
}

const _pageArgs = ChatRouteArgs(
    session: ChatSession(
      userAUid: 'a',
      userBUid: 'b',
      currentUserUid: 'a',
    ),
    otherUserName: 'Deniz');

Widget _pageApp(_FakeChatRepository repository,
        {double textScale = 1, _Safety? safety}) =>
    ProviderScope(
      overrides: [
        chatRepositoryProvider.overrideWithValue(repository),
        authControllerProvider.overrideWith(_AuthenticatedAuth.new),
        if (safety != null) safetyRepositoryProvider.overrideWithValue(safety)
      ],
      child: MaterialApp(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!),
          home: const ChatPage(args: _pageArgs)),
    );

const _conversation =
    Conversation(userAUid: 'a', userBUid: 'b', matchId: 'a_b');

ChatMessage _message(String text, String senderUid) => ChatMessage(
      messageId: text,
      conversationId: 'a_b',
      senderUid: senderUid,
      text: text,
      createdAt: DateTime(2026, 1, 1),
    );

class _AuthenticatedAuth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
        AuthUser(id: 'a', email: null, emailVerified: true),
      );
}

class _Safety implements SafetyRepository {
  final blocks = <BlockedUser>[];
  final reports = <UserReport>[];
  bool failBlock = false, alsoBlock = false;
  @override
  Future<void> blockUser(BlockedUser value) async {
    blocks.add(value);
    if (failBlock) throw const SafetyFailure('saveFailed');
  }

  @override
  Future<void> reportUser(UserReport value, {bool alsoBlock = false}) async {
    reports.add(value);
    this.alsoBlock = alsoBlock;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatRepository implements ChatRepository {
  _FakeChatRepository({
    this.messages = const [],
    this.olderMessages = const [],
    this.firstCursor,
    this.conversationCompleter,
    this.failLoad = false,
    this.live,
  });

  final List<ChatMessage> messages;
  final List<ChatMessage> olderMessages;
  final Object? firstCursor;
  final Completer<Conversation?>? conversationCompleter;
  final sentTexts = <String>[];
  bool failLoad;
  bool failSend = false;
  final StreamController<List<ChatMessage>>? live;
  var conversationCalls = 0;

  @override
  Future<Conversation?> getConversationForMatch(
      String userAUid, String userBUid) {
    conversationCalls++;
    if (failLoad) return Future.error(const ChatFailure('loadFailed'));
    return conversationCompleter?.future ?? Future.value(_conversation);
  }

  @override
  Future<ChatMessagePage> getMessages(
    String conversationId, {
    required String currentUserUid,
    Object? cursor,
    int pageSize = 30,
  }) async =>
      cursor == null
          ? ChatMessagePage(messages: messages, cursor: firstCursor)
          : ChatMessagePage(messages: olderMessages);

  @override
  Stream<List<ChatMessage>> watchMessages(
          String conversationId, String currentUserUid) =>
      live?.stream ?? const Stream.empty();

  @override
  Future<ChatMessage> sendMessage(
      String conversationId, String senderUid, String text) async {
    if (failSend) throw const ChatFailure('saveFailed');
    sentTexts.add(text);
    return _message('sent', senderUid);
  }

  @override
  Future<Conversation> createConversationIfNeeded(
          String userAUid, String userBUid) async =>
      _conversation;
}
