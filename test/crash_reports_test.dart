import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nox/core/crash/crash_reports.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/widgets/broken_view.dart';

void main() {
  late List<(String, bool)> sent;
  late CrashReports reports;
  setUp(() {
    sent = [];
    reports = CrashReports(
        (what, stack, {required fatal}) async => sent.add((what, fatal)));
  });

  test('a report names the error but never what a member wrote', () {
    const secret = 'Ada ada@test.invalid seni özledim';
    for (final (error, what) in <(Object, String)>[
      (const FormatException('bad', secret), 'FormatException'),
      (ArgumentError.value(secret), 'ArgumentError'),
      (Exception(secret), '_Exception'),
      (secret, 'String'),
      (
        PlatformException(code: 'denied', message: secret, details: secret),
        'PlatformException(denied)'
      ),
      (
        FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
            message: secret),
        'cloud_firestore/permission-denied'
      ),
      (StateError('No element'), 'Bad state: No element'),
      (FlutterError('Something overflowed.\n$secret'), 'Something overflowed.'),
    ]) {
      expect(CrashReports.describe(error), what);
    }
  });

  test('being offline is no defect', () {
    for (final error in [
      const SocketException('x'),
      TimeoutException('x'),
      FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      FirebaseException(plugin: 'functions', code: 'unava\u0131lable'),
    ]) {
      reports.report(error, StackTrace.current);
    }
    expect(sent, isEmpty);
  });

  test('the same error at the same place is sent once', () {
    final here = StackTrace.current;
    for (var i = 0; i < 5; i++) {
      reports.report(StateError('a'), here);
    }
    reports.report(StateError('b'), here);
    expect(sent, [('Bad state: a', true), ('Bad state: b', true)]);
  });

  test('a report that cannot be sent disturbs nobody', () async {
    CrashReports((_, __, {required fatal}) async => throw StateError('offline'))
        .report(StateError('a'), null);
    await Future<void>.delayed(Duration.zero);
  });

  test('mistakes hidden behind a page are reported, failed requests are not',
      () async {
    final c = ProviderContainer(observers: [reports]);
    addTearDown(c.dispose);
    for (final error in <Object>[
      StateError('ours'),
      Exception('a refused request'),
      FirebaseException(plugin: 'functions', code: 'unavailable'),
      FirebaseException(plugin: 'functions', code: 'internal'),
    ]) {
      final provider = FutureProvider<int>((_) async => throw error);
      c.listen(provider, (_, __) {}, onError: (_, __) {});
      await expectLater(c.read(provider.future), throwsA(anything));
    }
    expect(sent, [('Bad state: ours', false), ('functions/internal', false)]);
  });

  test('errors of the framework and of the background arrive', () {
    final framework = FlutterError.onError;
    final background = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = framework;
      PlatformDispatcher.instance.onError = background;
    });
    FlutterError.onError = (_) {};
    reports.listen();
    FlutterError.onError!(FlutterErrorDetails(exception: StateError('a')));
    FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('b'), silent: true));
    expect(
        PlatformDispatcher.instance.onError!(
            StateError('c'), StackTrace.current),
        isTrue);
    expect(sent, [('Bad state: a', true), ('Bad state: c', true)]);
  });

  test('nothing is sent from a development build', () async {
    expect(CrashReports.enabled, isFalse);
    expect(await CrashReports.start(), isNull);
  });

  testWidgets('a broken screen offers a way out, a small part stays small',
      (t) async {
    final router = GoRouter(initialLocation: '/x', routes: [
      GoRoute(path: '/home', builder: (_, __) => const Text('ev')),
      GoRoute(path: '/x', builder: (_, __) => const BrokenView()),
    ]);
    addTearDown(router.dispose);
    await t.pumpWidget(MaterialApp.router(
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router));
    await t.pumpAndSettle();
    expect(find.text('Bu ekran açılamadı'), findsOneWidget);
    await t.tap(find.text('Keşfet’e dön'));
    await t.pumpAndSettle();
    expect(find.text('ev'), findsOneWidget);
    // Nothing around it: no app, no theme, no direction.
    await t.pumpWidget(const BrokenView());
    expect(find.text('Bu ekran açılamadı'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    await t.pumpWidget(const Center(
        child: SizedBox(width: 160, height: 56, child: BrokenView())));
    expect(find.text('Bu bölüm gösterilemedi.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
