import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/features/discovery/domain/anonymous_alias.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/inbox/application/inbox_controller.dart';
import 'package:nox/features/inbox/data/inbox_repository.dart';
import 'package:nox/features/inbox/presentation/unread_mark.dart';

import 'hidden_chat_flow_test.dart' as hidden;

class FakeInbox implements InboxRepository {
  FakeInbox([this.entries = const []]);
  List<InboxEntry> entries;
  final seen = <String>[];
  var fails = false;
  final _changes = StreamController<List<InboxEntry>>.broadcast();
  void set(List<InboxEntry> next) => _changes.add(entries = next);

  @override
  Stream<List<InboxEntry>> watch(String uid) async* {
    yield entries;
    yield* _changes.stream;
  }

  @override
  Future<void> markSeen(String uid, String sessionId) async {
    seen.add('$uid $sessionId');
    if (fails) throw StateError('offline');
    set([
      for (final e in entries)
        e.sessionId == sessionId ? entry(id: sessionId, text: e.text) : e
    ]);
  }
}

InboxEntry entry(
        {String id = 'a_b',
        DiscoverySessionStatus status = DiscoverySessionStatus.hiddenChat,
        int index = 2,
        bool turn = true,
        bool opened = false,
        int unread = 0,
        String? text,
        int? voice,
        bool mine = false,
        DateTime? at}) =>
    InboxEntry(id,
        status: status,
        index: index,
        turn: turn,
        opened: opened,
        unread: unread,
        text: text,
        voice: voice,
        mine: mine,
        at: at ?? DateTime(2026, 1, 2, 3, 4));

void main() {
  late FakeInbox inbox;
  late hidden.Fixture f;
  setUp(() {
    inbox = FakeInbox();
    f = hidden.Fixture();
  });
  Future<ProviderContainer> open(WidgetTester t, String path,
      {bool large = false}) {
    t.view.physicalSize = Size(large ? 320 : 400, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    return f.open(t,
        path: path,
        keyboard: large,
        extra: [inboxRepositoryProvider.overrideWithValue(inbox)]);
  }

  test('reads what the server writes and skips what it does not know', () {
    final at = Timestamp.fromDate(DateTime(2026));
    final e = InboxEntry.fromFirestore('a_b', {
      'status': 'hiddenChat',
      'index': 2,
      'turn': true,
      'opened': false,
      'unread': 3,
      'text': 'Selam',
      'mine': false,
      'at': at
    })!;
    expect(
        (e.turn, e.unread, e.text, e.at), (true, 3, 'Selam', DateTime(2026)));
    expect(
        InboxEntry.fromFirestore('a_b', {'status': 'later', 'at': at}), isNull);
    expect(InboxEntry.fromFirestore('a_b', {'status': 'hiddenChat'}), isNull);
  });

  test('each stage has its own line', () {
    final l = AppLocalizations(const Locale('tr'));
    const questions = DiscoverySessionStatus.questions;
    expect({
      l.chatLine(entry(text: 'Selam')),
      l.chatLine(entry(text: 'Selam', mine: true)),
      l.chatLine(entry()),
      l.chatLine(entry(status: DiscoverySessionStatus.revealed)),
      l.chatLine(entry(status: questions)),
      l.chatLine(entry(status: questions, turn: false)),
      l.chatLine(entry(status: questions, opened: true)),
    }, hasLength(7));
    expect(l.chatLine(entry(text: 'Selam', mine: true)), 'Sen: Selam');
    expect(l.chatLine(entry(voice: 4, mine: true)), 'Sen: Sesli mesaj');
    expect(l.chatLine(entry(status: DiscoverySessionStatus.revealed, voice: 4)),
        'Sesli mesaj');
    final at = DateTime(2026, 5, 6, 7, 8);
    expect(l.shortTime(at, now: DateTime(2026, 5, 6, 22)), '07:08');
    expect(l.shortTime(at, now: DateTime(2026, 5, 7, 1)), '06.05');
  });

  testWidgets('the room shows the last word, whose turn it is, newest first',
      (t) async {
    f.sessions.values['a_c'] =
        hidden.session(other: 'c', status: DiscoverySessionStatus.questions);
    inbox.entries = [
      entry(id: 'a_c', status: DiscoverySessionStatus.questions, turn: false),
      entry(text: 'Neredesin?', unread: 12, at: DateTime(2026, 2, 3)),
    ];
    await open(t, '/discovery/room');
    expect(find.text('Neredesin?'), findsOneWidget);
    expect(find.text('Sıra sende'), findsOneWidget);
    expect(find.text('Sıra onda'), findsOneWidget);
    expect(find.text('9+'), findsOneWidget);
    expect(find.text('03.02'), findsOneWidget);
    double top(String uid) => t.getTopLeft(find.text(anonymousAlias(uid))).dy;
    expect(top('b'), lessThan(top('c')));
    inbox.set([
      entry(
          id: 'a_c',
          status: DiscoverySessionStatus.questions,
          at: DateTime(2026, 3, 1)),
      entry(text: 'Neredesin?', at: DateTime(2026, 2, 3)),
    ]);
    await t.pumpAndSettle();
    expect(top('c'), lessThan(top('b')));
    expect(find.text('9+'), findsNothing);
  });

  testWidgets('a conversation someone else starts appears by itself',
      (t) async {
    inbox.entries = [entry()];
    await open(t, '/discovery/room');
    expect(find.text(anonymousAlias('c')), findsNothing);
    f.sessions.values['a_c'] =
        hidden.session(other: 'c', status: DiscoverySessionStatus.questions);
    inbox.set([
      entry(),
      entry(id: 'a_c', status: DiscoverySessionStatus.questions, unread: 1)
    ]);
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await t.pumpAndSettle();
    expect(find.text(anonymousAlias('c')), findsOneWidget);
    f.sessions.values.remove('a_c');
    inbox.set([entry()]);
    await t.pumpAndSettle();
    expect(find.text(anonymousAlias('c')), findsNothing);
  });

  testWidgets('the menu counts conversations, not messages', (t) async {
    final handle = t.ensureSemantics();
    inbox.entries = [
      entry(unread: 5),
      entry(id: 'a_c', unread: 1),
      entry(id: 'a_d')
    ];
    await open(t, '/discovery/room');
    final nav = find.byKey(const ValueKey('main-bottom-navigation'));
    expect(find.descendant(of: nav, matching: find.text('2')), findsOneWidget);
    expect(find.bySemanticsLabel('Sohbet Odası, 2 sohbette yenilik var'),
        findsOneWidget);
    inbox.set([entry()]);
    await t.pumpAndSettle();
    expect(find.descendant(of: nav, matching: find.byType(Text)),
        findsNWidgets(5));
    handle.dispose();
  });

  testWidgets('what arrives in an open chat counts as seen', (t) async {
    inbox.entries = [entry(unread: 2), entry(id: 'a_c', unread: 1)];
    final c =
        await open(t, '/discovery/sessions/a_b/hidden-chat?userA=a&userB=b');
    expect(inbox.seen, ['a a_b']);
    expect(c.read(unreadChatsProvider), 1);
    inbox.set([entry(unread: 1, text: 'Orada mısın?')]);
    await t.pumpAndSettle();
    expect(inbox.seen, ['a a_b', 'a a_b']);
    // Not while something else covers it or the phone is locked.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    inbox.set([entry(unread: 1)]);
    await t.pump();
    await t.pump();
    expect(inbox.seen, hasLength(2));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(inbox.seen, hasLength(3));
  });

  testWidgets('a mark that could not be saved stays without a storm',
      (t) async {
    inbox
      ..fails = true
      ..entries = [entry(unread: 1)];
    final c =
        await open(t, '/discovery/sessions/a_b/hidden-chat?userA=a&userB=b');
    expect(inbox.seen, hasLength(1));
    expect(c.read(unreadChatsProvider), 1);
  });

  testWidgets('fits a small screen with large text', (t) async {
    inbox.entries = [entry(unread: 3, text: 'uzun bir mesaj ' * 9)];
    await open(t, '/discovery/room', large: true);
    expect(t.takeException(), isNull);
    expect(find.byType(UnreadMark), findsWidgets);
  });
}
