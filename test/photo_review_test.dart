import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/moderation/application/photo_review_controller.dart';
import 'package:nox/features/moderation/data/photo_review_api.dart';
import 'package:nox/features/moderation/presentation/photo_review_page.dart';
import 'package:nox/features/profile/presentation/account_settings_page.dart';

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'boss', email: 'boss@example.com', emailVerified: true));
}

final _picture = img.encodePng(img.Image(width: 3, height: 4));

class _Api implements PhotoReviewApi {
  var admin = true, total = 0;
  var items = <WaitingPhoto>[];
  final gone = <String>{}, calls = <String>[];
  var lists = 0;
  PhotoReviewFailure? listFailure, decideFailure, photoFailure;
  Completer<void>? hold;

  @override
  Future<bool> allowed() async => admin;
  @override
  Future<({int total, List<WaitingPhoto> items})> waiting() async {
    lists++;
    if (listFailure != null) throw listFailure!;
    return (total: total == 0 ? items.length : total, items: items);
  }

  @override
  Future<ReviewedPhoto?> photo(String id) async {
    if (photoFailure != null) throw photoFailure!;
    return gone.contains(id) ? null : ReviewedPhoto(_picture, 'sha-$id');
  }

  @override
  Future<void> decide(String id, String sha, PhotoDecision decision) async {
    await hold?.future;
    if (decideFailure != null) throw decideFailure!;
    calls.add('$id $sha ${decision.name}');
  }
}

const _reported =
    WaitingPhoto(id: '1', reason: 'reported', name: 'Deniz', age: 30);
const _copied = WaitingPhoto(id: '2', reason: 'duplicate', name: 'Arda');

void main() {
  late _Api api;
  setUp(() => api = _Api()..items = [_reported, _copied]);

  Future<void> open(WidgetTester t,
      {Widget page = const PhotoReviewPage()}) async {
    await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          photoReviewApiProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
            theme: NoxTheme.dark,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: page)));
    await t.pumpAndSettle();
  }

  bool enabled(WidgetTester t, String label) => t
      .widget<ButtonStyleButton>(find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)))
      .enabled;

  testWidgets('approving and rejecting name the picture that was shown',
      (t) async {
    await open(t);
    expect(find.text('2 fotoğraf bekliyor'), findsOneWidget);
    expect(find.text('Şikâyet edildi'), findsOneWidget);
    expect(find.text('Deniz, 30'), findsOneWidget);
    await t.tap(find.text('Onayla'));
    await t.pumpAndSettle();
    expect(find.text('Aynı fotoğraf başka bir hesapta da var'), findsOneWidget);
    await t.tap(find.text('Reddet'));
    await t.pumpAndSettle();
    expect(api.calls, ['1 sha-1 approve', '2 sha-2 reject']);
    expect(find.text('Bekleyen fotoğraf yok'), findsOneWidget);
  });

  testWidgets('a decision can be taken back', (t) async {
    await open(t);
    await t.tap(find.text('Reddet'));
    await t.pumpAndSettle();
    await t.tap(find.text('Geri al'));
    await t.pumpAndSettle();
    expect(api.calls, ['1 sha-1 reject', '1 sha-1 undo']);
    expect(find.text('Deniz, 30'), findsOneWidget);
    expect(find.text('2 fotoğraf bekliyor'), findsOneWidget);
  });

  testWidgets('two quick taps decide once', (t) async {
    api.hold = Completer();
    await open(t);
    await t.tap(find.text('Onayla'));
    await t.pump();
    expect(enabled(t, 'Reddet'), isFalse);
    await t.tap(find.text('Reddet'), warnIfMissed: false);
    api.hold!.complete();
    await t.pumpAndSettle();
    expect(api.calls, ['1 sha-1 approve']);
  });

  testWidgets('nothing can be decided about a picture that did not open',
      (t) async {
    api.photoFailure = const PhotoReviewFailure('unavailable');
    await open(t);
    expect(find.text('Fotoğraf açılamadı.'), findsOneWidget);
    expect([enabled(t, 'Onayla'), enabled(t, 'Reddet')], [false, false]);
    api.photoFailure = null;
    await t.tap(find.text('Tekrar dene'));
    await t.pumpAndSettle();
    expect(enabled(t, 'Onayla'), isTrue);
  });

  testWidgets('a photo that no longer waits is passed over', (t) async {
    api.gone.add('1');
    await open(t);
    expect(find.text('Arda'), findsOneWidget);
    expect(find.text('1 fotoğraf bekliyor'), findsOneWidget);
  });

  testWidgets('a failed save keeps the photo; a changed one reloads the list',
      (t) async {
    api.decideFailure = const PhotoReviewFailure('unavailable');
    await open(t);
    await t.tap(find.text('Onayla'));
    await t.pumpAndSettle();
    expect(find.textContaining('Kaydedilemedi'), findsOneWidget);
    expect(find.text('Deniz, 30'), findsOneWidget);
    expect(api.lists, 1);
    api.decideFailure = const PhotoReviewFailure('changed');
    api.items = [_copied];
    await t.tap(find.text('Onayla'));
    await t.pumpAndSettle();
    expect(api.lists, 2);
    expect(find.text('Arda'), findsOneWidget);
  });

  testWidgets('later moves on, and more are fetched when these are done',
      (t) async {
    api.total = 3;
    await open(t);
    await t.tap(find.text('Sonraya bırak'));
    await t.pumpAndSettle();
    expect(find.text('Arda'), findsOneWidget);
    await t.tap(find.text('Onayla'));
    await t.pumpAndSettle();
    expect(api.lists, 1);
    await t.tap(find.text('Onayla'));
    await t.pumpAndSettle();
    expect(api.lists, 2);
  });

  testWidgets('the server’s refusal shows no photos', (t) async {
    api.listFailure = const PhotoReviewFailure('accessDenied');
    await open(t);
    expect(find.text('Bu ekranı açamazsın'), findsOneWidget);
    expect(find.text('Onayla'), findsNothing);
  });

  testWidgets('only an administrator finds it in the settings', (t) async {
    api.admin = false;
    await open(t, page: const AccountSettingsPage());
    expect(find.text('Fotoğraf onayı'), findsNothing);
    expect(find.text('Profilini Düzenle'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    api.admin = true;
    await open(t, page: const AccountSettingsPage());
    expect(find.text('Fotoğraf onayı'), findsOneWidget);
  });

  test('the api reads what the server sends', () async {
    final sent = <Object>[];
    final real = CallablePhotoReviewApi(invoke: (name, data) async {
      sent.add([name, data]);
      return switch (name) {
        'getPhotoReviews' => {
            'total': 1,
            'items': [
              {'id': 'x', 'reason': 'unsure', 'name': null, 'age': null}
            ]
          },
        'getReviewPhoto' => {'bytes': null, 'sha': null},
        _ => {'done': true},
      };
    });
    final list = await real.waiting();
    expect((list.total, list.items.single.id, list.items.single.name),
        (1, 'x', null));
    expect(await real.photo('x'), isNull);
    await real.decide('x', 's', PhotoDecision.undo);
    expect(sent.last, [
      'decidePhoto',
      {'id': 'x', 'sha': 's', 'decision': 'undo'}
    ]);
  });
}
