import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nox/features/discovery/domain/discovery_chat_message.dart';
import 'package:nox/features/discovery/domain/discovery_conversation.dart';
import 'package:nox/features/discovery/domain/discovery_conversation_repository.dart';
import 'package:nox/features/safety/data/message_rate.dart';
import 'package:nox/features/safety/domain/message_signs.dart';

import 'hidden_chat_flow_test.dart' as hidden;

class _Db extends Mock implements FirebaseFirestore {}

// ignore: subtype_of_sealed_class
class _Col extends Mock implements CollectionReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _Doc extends Mock implements DocumentReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _Snap extends Mock implements DocumentSnapshot<Map<String, dynamic>> {}

class _Tx extends Mock implements Transaction {}

class _Slow extends hidden.Conversations {
  var tooFast = false;
  @override
  Future<DiscoveryChatMessage> sendMessage(
      {required DiscoveryConversation conversation,
      required String senderUid,
      required String text}) {
    if (tooFast) throw const DiscoveryConversationFailure('tooFast');
    return super.sendMessage(
        conversation: conversation, senderUid: senderUid, text: text);
  }
}

class _Fixture extends hidden.Fixture {
  final slow = _Slow();
  @override
  hidden.Conversations get conversations => slow;
}

void main() {
  group('signs', () {
    const rude = {MessageSign.rude};
    for (final text in [
      'Siktir git',
      'SİKTİR',
      's i k t i r',
      'a.m.k',
      'amkkk',
      'Orospu çocuğu',
      '0rospu',
      'OROSPUSUN',
      'gerizekalı mısın',
      'Geri zekalısın sen',
      'çok salaksın',
      'piç kurusu',
      'Seni öldürürüm',
      'evini biliyorum',
      'Pişman ederim seni',
      'nude atsana',
      'Fuck you',
    ]) {
      test('rude: $text', () => expect(messageSigns(text), rude));
    }
    for (final text in [
      'Bu aralar sık sık sinemaya gidiyorum',
      'Canımı sıktı biraz',
      'Kahvemi sıkıştırdım',
      'Trafikte sıkışıp kaldım',
      'Kaşarlı tost severim',
      'Amina adında bir arkadaşım var',
      'Annemin sözünü götürdüm',
      'Bir pic atarım sonra',
      'Ne kadar aptalım, unutmuşum',
      'Malzemeleri aldım',
      'Gülmekten öldüm',
      'Bana sıkı sarıl',
      'Ocak ayında geliyorum',
      'Amcam da öyle derdi',
      'Köpeğim çok tatlı',
      'Para her şey değil',
      'Geldim.Sonra yine konuşalım',
      'Saat 10.30 gibi',
      'Trabzon 61',
      '',
    ]) {
      test('fine: “$text”', () => expect(messageSigns(text), isEmpty));
    }
    test('money and links', () {
      expect(messageSigns('TR12 0001 0002 0003 0004 0005 06'),
          {MessageSign.money});
      expect(messageSigns('IBAN atıyorum'), {MessageSign.money});
      expect(messageSigns('bana biraz borç verir misin'), {MessageSign.money});
      expect(messageSigns('https://ornek.com'), {MessageSign.link});
      expect(messageSigns('t.me/birisi'), {MessageSign.link});
      expect(messageSigns('site: Ornek.COM'), {MessageSign.link});
    });
  });

  group('rate', () {
    late _Db db;
    late _Doc rate, message;
    late _Tx tx;
    late Map<String, dynamic>? old;
    late List<Object?> written;
    setUpAll(() => registerFallbackValue(_Doc()));
    setUp(() {
      db = _Db();
      rate = _Doc();
      message = _Doc();
      tx = _Tx();
      old = null;
      written = [];
      final rates = _Col(), parent = _Col(), chat = _Doc(), snap = _Snap();
      when(() => db.collection('messageRates')).thenReturn(rates);
      when(() => rates.doc('a')).thenReturn(rate);
      when(() => message.id).thenReturn('m');
      when(() => message.parent).thenReturn(parent);
      when(() => parent.parent).thenReturn(chat);
      when(() => chat.id).thenReturn('a_b');
      when(() => tx.get(rate)).thenAnswer((_) async => snap);
      when(() => snap.data()).thenAnswer((_) => old);
      when(() => tx.set<Map<String, dynamic>>(any(), any())).thenAnswer((i) {
        written.add(i.positionalArguments[1]);
        return tx;
      });
      when(() => db.runTransaction<void>(any())).thenAnswer((i) => (i
          .positionalArguments
          .single as Future<void> Function(Transaction))(tx));
    });
    Future<void> send() => MessageRate(db).write('a', message, {'text': 'x'});
    void refuse(String code) =>
        when(() => db.runTransaction<void>(any())).thenAnswer((i) async {
          await (i.positionalArguments.single as Future<void> Function(
              Transaction))(tx);
          throw FirebaseException(plugin: 'firestore', code: code);
        });

    test('counts on, and asks for a new minute when it is full', () async {
      await send();
      expect(written, [
        {'since': FieldValue.serverTimestamp(), 'count': 1, 'message': 'a_b/m'},
        {'text': 'x'}
      ]);
      final since = Timestamp.now();
      old = {'since': since, 'count': 7};
      written.clear();
      await send();
      expect(written.first, {'since': since, 'count': 8, 'message': 'a_b/m'});
      old = {'since': since, 'count': MessageRate.limit};
      written.clear();
      await send();
      expect((written.first as Map)['count'], 1);
    });
    test('only a refused new minute means too fast', () async {
      refuse('permission-denied');
      old = {'since': Timestamp.now(), 'count': MessageRate.limit};
      await expectLater(send(), throwsA(isA<MessageTooFast>()));
      old = {'since': Timestamp.now(), 'count': 3};
      await expectLater(send(), throwsA(isA<FirebaseException>()));
      old = {
        'since': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(hours: 1))),
        'count': MessageRate.limit
      };
      await expectLater(send(), throwsA(isA<FirebaseException>()));
      refuse('unavailable');
      old = {'since': Timestamp.now(), 'count': MessageRate.limit};
      await expectLater(send(), throwsA(isA<FirebaseException>()));
    });
  });

  group('chat', () {
    late _Fixture f;
    setUp(() => f = _Fixture());
    Future<void> type(WidgetTester t, String text) async {
      await t.enterText(find.byType(TextField), text);
      await t.pump();
      await t.tap(find.byTooltip('Gönder'));
      await t.pumpAndSettle();
    }

    testWidgets('asks before hurtful words; both answers are possible',
        (t) async {
      await f.open(t);
      await type(t, 'çok salaksın');
      expect(find.text('Bu söz kırıcı olabilir'), findsOneWidget);
      await t.tap(find.text('Düzelt'));
      await t.pumpAndSettle();
      expect(f.slow.writes, 0);
      expect(find.text('çok salaksın'), findsOneWidget);
      await t.tap(find.byTooltip('Gönder'));
      await t.pumpAndSettle();
      await t.tap(find.text('Yine de gönder'));
      await t.pumpAndSettle();
      expect(f.slow.writes, 1);
      // Nothing is hinted about one's own message.
      expect(find.text('Rahatsız etti mi?'), findsNothing);
      await type(t, 'özür dilerim');
      expect(f.slow.writes, 2);
    });

    testWidgets('who writes too fast keeps the words and the chat', (t) async {
      f.slow.tooFast = true;
      await f.open(t);
      await type(t, 'bir söz daha');
      expect(find.textContaining('Çok hızlı yazdın'), findsOneWidget);
      expect(find.text('bir söz daha'), findsOneWidget);
      f.slow.tooFast = false;
      await t.tap(find.byTooltip('Gönder'));
      await t.pumpAndSettle();
      expect(find.textContaining('Çok hızlı yazdın'), findsNothing);
      expect(f.slow.writes, 1);
    });

    testWidgets('the receiver is offered help and warned about money',
        (t) async {
      t.view.physicalSize = const Size(320, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await f.open(t, keyboard: true);
      f.slow.live('discovery_a_b').add([
        _from('b', '1', 'gerizekalı, bana para gönder'),
      ]);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.textContaining('Tanımadığın birine para'), findsOneWidget);
      await t.ensureVisible(find.text('Rahatsız etti mi?'));
      await t.pumpAndSettle();
      await t.tap(find.text('Rahatsız etti mi?'));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.flag_outlined), findsOneWidget);
      expect(find.byIcon(Icons.block_outlined), findsOneWidget);
    });
  });
}

DiscoveryChatMessage _from(String uid, String id, String text) =>
    DiscoveryChatMessage(
        id: id,
        conversationId: 'discovery_a_b',
        senderUid: uid,
        text: text,
        createdAt: DateTime(2026, 1, 1, 12, int.parse(id)));
