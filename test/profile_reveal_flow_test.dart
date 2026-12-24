import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nox/features/discovery/application/profile_reveal_controller.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/presentation/public_profile_detail_page.dart';
import 'package:nox/features/discovery/data/profile_reveal_api.dart';
import 'package:nox/features/discovery/domain/discovery_session.dart';
import 'package:nox/features/discovery/presentation/photo_reveal_page.dart';
import 'hidden_chat_flow_test.dart' as hidden;

void main() {
  for (final revealed in [false, true]) {
    testWidgets(
        'legacy profile detail requires server mutual consent ($revealed)',
        (t) async {
      final f = hidden.Fixture();
      f.reveals.result =
          ProfileRevealState(requested: revealed, revealed: revealed);
      final c = f.container();
      await t.pumpWidget(UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const PublicProfileDetailPage(
                profile: PublicProfile(
                    uid: 'b',
                    displayName: 'Protected name',
                    bio: 'Protected bio',
                    photoUrls: ['secret URL'])),
          )));
      await t.pumpAndSettle();
      expect(find.text('Protected name'), findsOneWidget);
      expect(find.text('Protected bio'), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(find.text(revealed ? 'Fotoğrafları Gör' : 'Fotoğraflar kapalı.'),
          findsOneWidget);
    });
  }
  testWidgets('closed photos of someone not matched yet are not an error',
      (t) async {
    final c = hidden.Fixture().container(extra: [
      profileRevealApiProvider.overrideWithValue(_NoAccess()),
    ]);
    await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(
            locale: Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: PublicProfileDetailPage(
                profile: PublicProfile(uid: 'b', displayName: 'Deniz')))));
    await t.pumpAndSettle();
    expect(find.text('Fotoğraflar kapalı.'), findsOneWidget);
    expect(find.text('Tekrar dene'), findsNothing);
  });
  testWidgets(
      'independent request shows only own saved choice, loading prevents repeated requests',
      (t) async {
    final f = hidden.Fixture();
    f.reveals.pending = Completer();
    await f.open(t);
    expect(find.text('Fotoğrafları Aç'), findsOneWidget);
    expect(find.text('Deniz'), findsNothing);
    await t.ensureVisible(find.text('Fotoğrafları Aç'));
    await t.tap(find.text('Fotoğrafları Aç'));
    await t.pumpAndSettle();
    await t.tap(find.text('Onay Ver'));
    await t.pump();
    await t.pump();
    expect(f.reveals.requests, 1);
    expect(
        t
            .widget<TextButton>(find.widgetWithText(TextButton, 'Yükleniyor…'))
            .onPressed,
        isNull);
    f.reveals.pending!
        .complete(const ProfileRevealState(requested: true, revealed: false));
    await t.pumpAndSettle();
    expect(find.textContaining('Onayın kaydedildi.'), findsOneWidget);
    expect(find.text('Fotoğrafları Aç'), findsNothing);
    expect(find.byType(PhotoRevealPage), findsNothing);
    expect(f.reveals.profiles, 0);
    expect(find.byType(Image), findsNothing);
  });
  testWidgets('request error permits retry through persisted own state',
      (t) async {
    final f = hidden.Fixture();
    f.reveals.failRequest = true;
    await f.open(t);
    await hidden.tap(t, 'Fotoğrafları Aç');
    await hidden.tap(t, 'Onay Ver');
    expect(find.text('İstek durumuna erişilemedi.'), findsOneWidget);
    f.reveals.failRequest = false;
    await hidden.tap(t, 'Tekrar dene');
    await hidden.tap(t, 'Fotoğrafları Aç');
    await hidden.tap(t, 'Onay Ver');
    expect(f.reveals.requests, 2);
    expect(find.textContaining('Onayın kaydedildi.'), findsOneWidget);
  });
  testWidgets(
      'mutual response opens Photo Reveal and returns to same persisted conversation',
      (t) async {
    final f = hidden.Fixture();
    f.conversations.messages['discovery_a_b'] = [
      f.conversations.message('m', 'discovery_a_b', 'Geçmiş mesaj')
    ];
    f.reveals.pending = Completer();
    f.reveals.onRequest = () {
      f.sessions.values['a_b'] =
          hidden.session(status: DiscoverySessionStatus.revealed);
      f.sessions.changes.add(f.sessions.values['a_b']);
    };
    await f.open(t);
    expect(f.conversations.creates, 1);
    await t.ensureVisible(find.text('Fotoğrafları Aç'));
    await t.tap(find.text('Fotoğrafları Aç'));
    await t.pumpAndSettle();
    await t.tap(find.text('Onay Ver'));
    await t.pump();
    await t.pump();
    f.reveals.pending!
        .complete(const ProfileRevealState(requested: true, revealed: true));
    await t.pumpAndSettle();
    expect(find.byType(PhotoRevealPage), findsOneWidget);
    expect(find.text('Deniz, 28'), findsOneWidget);
    expect(find.text('Fotoğraf eklenmemiş.'), findsOneWidget);
    await hidden.tap(t, 'Sohbete Devam Et');
    expect(find.text('Geçmiş mesaj'), findsOneWidget);
    expect(f.conversations.creates, 1);
    expect(f.conversations.messages.keys, contains('discovery_a_b'));
  });
  testWidgets(
      'other participant mutual session snapshot opens same reveal result',
      (t) async {
    final f = hidden.Fixture();
    await f.open(t);
    f.sessions.changes.add(f.sessions.values['a_b']);
    await t.pumpAndSettle();
    f.sessions.values['a_b'] =
        hidden.session(status: DiscoverySessionStatus.revealed);
    f.sessions.changes.add(f.sessions.values['a_b']);
    await t.pumpAndSettle();
    expect(find.byType(PhotoRevealPage), findsOneWidget);
    expect(find.text('Deniz, 28'), findsOneWidget);
    expect(f.reveals.requests, 0);
  });
  testWidgets('reopen preserves own saved choice without another write',
      (t) async {
    final f = hidden.Fixture();
    f.reveals.result =
        const ProfileRevealState(requested: true, revealed: false);
    await f.open(t);
    expect(find.textContaining('Onayın kaydedildi.'), findsOneWidget);
    expect(find.text('Fotoğrafları Aç'), findsNothing);
    expect(f.reveals.requests, 0);
  });
  testWidgets(
      'protected profile direct route before mutual consent fails closed',
      (t) async {
    final f = hidden.Fixture();
    await f.open(t, path: '/discovery/sessions/a_b/reveal?userA=a&userB=b');
    expect(find.text('Deniz, 28'), findsNothing);
    expect(find.byType(Image), findsNothing);
    expect(f.reveals.profiles, 0);
  });
  testWidgets('revealed reopen, error retry and live closure remove identity',
      (t) async {
    final f = hidden.Fixture();
    f.sessions.values['a_b'] =
        hidden.session(status: DiscoverySessionStatus.revealed);
    f.reveals.failProfile = true;
    await f.open(t, path: '/discovery/sessions/a_b/reveal?userA=a&userB=b');
    expect(find.text('Profil açılamadı.'), findsOneWidget);
    f.reveals.failProfile = false;
    await hidden.tap(t, 'Tekrar dene');
    expect(find.text('Deniz, 28'), findsOneWidget);
    f.sessions.changes
        .add(hidden.session(status: DiscoverySessionStatus.closed));
    await t.pumpAndSettle();
    expect(find.text('Deniz, 28'), findsNothing);
    expect(find.text('Bu profile erişimin yok.'), findsOneWidget);
  });
  testWidgets('Photo Reveal supports small screen and double text scale',
      (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final f = hidden.Fixture();
    f.sessions.values['a_b'] =
        hidden.session(status: DiscoverySessionStatus.revealed);
    await f.open(t,
        path: '/discovery/sessions/a_b/reveal?userA=a&userB=b', keyboard: true);
    await t.ensureVisible(find.text('Sohbete Devam Et'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Deniz, 28'), findsOneWidget);
  });
}

class _NoAccess implements ProfileRevealApi {
  static const _denied = ProfileRevealFailure('accessDenied');
  @override
  Future<ProfileRevealState> state(String sessionId) async => throw _denied;
  @override
  Future<ProfileRevealState> request(String sessionId) async => throw _denied;
  @override
  Future<RevealedProfile> profile(String sessionId) async => throw _denied;
}
