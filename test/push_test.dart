import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/core/routing/app_router.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/inbox/application/inbox_controller.dart';
import 'package:nox/features/notifications/application/push_controller.dart';
import 'package:nox/features/notifications/data/push_messaging.dart';

import 'hidden_chat_flow_test.dart' as hidden;
import 'inbox_test.dart' show FakeInbox;

class FakePhone implements PushMessaging {
  FakePhone({this.answer, this.system = true});
  bool? answer;
  bool system;
  bool grants = true;
  var address = 'token-1';
  String? start;
  var forgotten = 0, questions = 0;
  final fresh = StreamController<String>.broadcast();
  final taps = StreamController<String?>.broadcast();
  @override
  Future<bool> allowed() async => system;
  @override
  Future<bool> request() async {
    questions++;
    return system = grants;
  }

  @override
  Future<String?> token() async => address;
  @override
  Stream<String> get tokens => fresh.stream;
  @override
  Future<void> forgetToken() async => forgotten++;
  @override
  Stream<String?> get opened => taps.stream;
  @override
  Future<String?> openedAtStart() async => start;
  @override
  Future<bool?> agreed() async => answer;
  @override
  Future<void> setAgreed(bool agreed) async => answer = agreed;
}

class FakePushSettings implements PushSettings {
  final registered = <String>[];
  final off = <PushKind>{};
  var fails = false;
  final _changes = StreamController<Set<PushKind>>.broadcast();
  @override
  Future<void> register(String token, String language) async {
    if (fails) throw StateError('offline');
    registered.add('$token $language');
  }

  @override
  Stream<Set<PushKind>> watchOff(String uid) async* {
    yield {...off};
    yield* _changes.stream;
  }

  @override
  Future<void> set(String uid, PushKind kind, bool on) async {
    if (fails) throw StateError('offline');
    on ? off.remove(kind) : off.add(kind);
    _changes.add({...off});
  }
}

class _Auth extends AuthController {
  @override
  AuthState build() => member('a');
  static AuthState member(String id) => AuthState.authenticated(
      AuthUser(id: id, email: '$id@example.com', emailVerified: true));
  void become(String? id) =>
      state = id == null ? const AuthState.unauthenticated() : member(id);
}

void main() {
  late FakePhone phone;
  late FakePushSettings settings;
  late hidden.Fixture f;
  setUp(() {
    phone = FakePhone();
    settings = FakePushSettings();
    f = hidden.Fixture();
  });
  Future<ProviderContainer> open(WidgetTester t, String path,
      {bool large = false}) {
    t.view.physicalSize = Size(large ? 320 : 400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    return f.open(t, path: path, keyboard: large, extra: [
      authControllerProvider.overrideWith(_Auth.new),
      inboxRepositoryProvider.overrideWithValue(FakeInbox()),
      pushMessagingProvider.overrideWithValue(phone),
      pushSettingsProvider.overrideWithValue(settings),
    ]);
  }

  Future<void> run(WidgetTester t, ProviderContainer c) async {
    c.listen(pushServiceProvider, (_, __) {});
    await t.pumpAndSettle();
  }

  String where(ProviderContainer c) =>
      c.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;

  testWidgets('no address leaves the phone before the member agreed',
      (t) async {
    // The system allows it, as older phones do; the member was not asked yet.
    final c = await open(t, '/discovery/room');
    await run(t, c);
    expect(settings.registered, isEmpty);
    expect(find.text('Söz gelince haberin olsun mu?'), findsOneWidget);
    await t.tap(find.text('Haber ver'));
    await t.pumpAndSettle();
    expect(phone.answer, isTrue);
    expect(settings.registered, ['token-1 tr']);
    expect(find.text('Söz gelince haberin olsun mu?'), findsNothing);
  });

  testWidgets('“not now” is remembered, also where the system allows it',
      (t) async {
    final c = await open(t, '/discovery/room');
    await run(t, c);
    await t.tap(find.text('Şimdi değil'));
    await t.pumpAndSettle();
    expect(find.text('Söz gelince haberin olsun mu?'), findsNothing);
    c.invalidate(pushAccessProvider);
    await t.pumpAndSettle();
    expect(c.read(pushAccessProvider).value, PushAccess.off);
    expect(phone.questions, 0);
    expect(settings.registered, isEmpty);
  });

  testWidgets('the phone follows the account that is signed in', (t) async {
    phone.answer = true;
    final c = await open(t, '/settings');
    await run(t, c);
    expect(settings.registered, ['token-1 tr']);
    phone.fresh.add('token-2');
    await t.pumpAndSettle();
    expect(settings.registered.last, 'token-2 tr');
    phone.address = 'token-2';
    final auth = c.read(authControllerProvider.notifier) as _Auth;
    auth.become(null);
    await t.pumpAndSettle();
    expect(phone.forgotten, 1);
    phone.address = 'token-3';
    auth.become('b');
    await t.pumpAndSettle();
    expect(settings.registered, ['token-1 tr', 'token-2 tr', 'token-3 tr']);
  });

  testWidgets('a failed registration is tried again', (t) async {
    phone.answer = true;
    settings.fails = true;
    final c = await open(t, '/settings');
    await run(t, c);
    settings.fails = false;
    c.invalidate(pushAccessProvider);
    await t.pumpAndSettle();
    expect(settings.registered, ['token-1 tr']);
  });

  testWidgets('a tap opens its list and nothing else', (t) async {
    final c = await open(t, '/settings');
    await run(t, c);
    phone.taps.add('/settings/members');
    phone.taps.add(null);
    await t.pumpAndSettle();
    expect(where(c), '/settings');
    phone.taps.add('room');
    await t.pumpAndSettle();
    expect(where(c), '/discovery/room');
  });

  testWidgets('a tap waits until someone is signed in', (t) async {
    phone.start = 'room';
    final c = await open(t, '/settings');
    final auth = c.read(authControllerProvider.notifier) as _Auth;
    auth.become(null);
    await t.pumpAndSettle();
    await run(t, c);
    expect(where(c), isNot('/discovery/room'));
    auth.become('a');
    await t.pumpAndSettle();
    expect(where(c), '/discovery/room');
  });

  testWidgets('each kind can be switched off; a failure is told', (t) async {
    phone.answer = true;
    await open(t, '/settings/notifications');
    expect(find.byType(SwitchListTile), findsNWidgets(4));
    expect(find.text('İzin ver'), findsNothing);
    await t.tap(find.text('Yeni mesaj'));
    await t.pumpAndSettle();
    expect(settings.off, {PushKind.messages});
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile).first).value,
        isFalse);
    settings.fails = true;
    await t.tap(find.text('Yeni mesaj'));
    await t.pumpAndSettle();
    expect(find.text('Kaydedilemedi. Tekrar deneyebilirsin.'), findsOneWidget);
    expect(settings.off, {PushKind.messages});
  });

  testWidgets('a refusal by the phone says where to change it', (t) async {
    phone
      ..system = false
      ..grants = false;
    await open(t, '/settings/notifications', large: true);
    await t.tap(find.text('İzin ver'));
    await t.pumpAndSettle();
    expect(find.textContaining('Telefonunun ayarlarından'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
