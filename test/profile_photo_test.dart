import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nox/features/profile/domain/user_profile.dart';
import 'package:nox/features/profile/domain/profile_repository.dart';
import 'package:nox/features/profile/application/profile_setup_controller.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/profile/application/profile_photo_controller.dart';
import 'package:nox/features/profile/data/photo_check_api.dart';
import 'package:nox/features/profile/domain/profile_photo.dart';
import 'package:nox/features/profile/presentation/profile_photo_section.dart';

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'a', email: 'a@example.com', emailVerified: true));
  void change(AuthState value) => state = value;
}

class _Photos implements ProfilePhotoRepository {
  final added = <String>[], removed = <String>[];
  PhotoFailure? failure;
  @override
  Future<void> add(String uid, Uint8List jpeg) async {
    if (failure != null) throw failure!;
    added.add(uid);
  }

  @override
  Future<void> remove(String uid, String reference) async =>
      removed.add('$uid:$reference');
  @override
  Future<Uint8List> load(String uid, String reference) async =>
      throw const PhotoFailure('loadFailed');
}

void main() {
  group('prepareProfilePhoto', () {
    test('removes GPS and all other EXIF data', () {
      final source = img.Image(width: 40, height: 20)
        ..clear(img.ColorRgb8(200, 10, 10));
      source.exif.imageIfd['Make'] = 'SecretPhone';
      source.exif.gpsIfd[0x0001] = img.IfdValueAscii('N');
      final original = img.encodeJpg(source);
      expect(String.fromCharCodes(original), contains('SecretPhone'));
      expect(img.decodeJpgExif(original)!.gpsIfd.isEmpty, isFalse);

      final result = prepareProfilePhoto(original);
      expect(String.fromCharCodes(result), isNot(contains('SecretPhone')));
      expect(String.fromCharCodes(result), isNot(contains('Exif')));
    });

    test('keeps the photo upright after dropping its orientation tag', () {
      final source = img.Image(width: 40, height: 20);
      source.exif.imageIfd.orientation = 6;
      final result = img.decodeJpg(prepareProfilePhoto(img.encodeJpg(source)))!;
      expect([result.width, result.height], [20, 40]);
    });

    test('bounds large and transparent images to a JPEG under the limit', () {
      final source = img.Image(width: 2400, height: 1200, numChannels: 4);
      final result = prepareProfilePhoto(img.encodePng(source));
      expect(result.length, lessThanOrEqualTo(maximumPhotoBytes));
      final decoded = img.decodeJpg(result)!;
      expect([decoded.width, decoded.height], [1600, 800]);
      expect(decoded.getPixel(5, 5).r, greaterThan(250));
    });

    test('rejects files that are not images', () {
      expect(
          () => prepareProfilePhoto(Uint8List.fromList([1, 2, 3, 4])),
          throwsA(isA<PhotoFailure>()
              .having((e) => e.code, 'code', 'unsupported')));
    });
  });

  group('photo section', () {
    late _Photos photos;
    late Future<Uint8List?> Function() pick;
    late ProviderContainer container;
    late _Choices choices;
    late List<PhotoCheck> checks;
    setUp(() {
      choices = _Choices();
      checks = [];
      photos = _Photos();
      pick = () async => Uint8List(1);
    });

    Future<void> open(WidgetTester t, {int count = 0}) async {
      await t.pumpWidget(ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_Auth.new),
            profilePhotoRepositoryProvider.overrideWithValue(photos),
            photoPickerProvider.overrideWithValue(() => pick()),
            photoPreparerProvider.overrideWithValue((bytes) async => bytes),
            profileRepositoryProvider.overrideWithValue(choices),
            photoCheckApiProvider.overrideWithValue(_Checks(() => checks)),
          ],
          child: MaterialApp(
              locale: const Locale('tr'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                  body: SingleChildScrollView(
                      child: ProfilePhotoSection(references: [
                for (var i = 0; i < count; i++) 'p$i'
              ]))))));
      await t.pumpAndSettle();
      container =
          ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    }

    testWidgets('adds the chosen photo to the signed-in member', (t) async {
      await open(t);
      await t.tap(find.text('Fotoğraf ekle'));
      await t.pumpAndSettle();
      expect(photos.added, ['a']);
    });

    testWidgets('cancelling the picker changes nothing', (t) async {
      pick = () async => null;
      await open(t);
      await t.tap(find.text('Fotoğraf ekle'));
      await t.pumpAndSettle();
      expect(photos.added, isEmpty);
      expect(find.text('Fotoğraf ekle'), findsOneWidget);
    });

    testWidgets('failure explains itself and allows a retry', (t) async {
      photos.failure = const PhotoFailure('networkError');
      await open(t);
      await t.tap(find.text('Fotoğraf ekle'));
      await t.pumpAndSettle();
      expect(find.textContaining('Bağlantı kurulamadı'), findsOneWidget);
      photos.failure = null;
      await t.tap(find.text('Fotoğraf ekle'));
      await t.pumpAndSettle();
      expect(photos.added, ['a']);
      expect(find.textContaining('Bağlantı kurulamadı'), findsNothing);
    });

    testWidgets('an account change during picking uploads nothing', (t) async {
      final pending = Completer<Uint8List?>();
      pick = () => pending.future;
      await open(t);
      await t.tap(find.text('Fotoğraf ekle'));
      await t.pump();
      (container.read(authControllerProvider.notifier) as _Auth).change(
          const AuthState.authenticated(
              AuthUser(id: 'b', email: 'b@example.com', emailVerified: true)));
      await t.pump();
      pending.complete(Uint8List(1));
      await t.pumpAndSettle();
      expect(photos.added, isEmpty);
      expect(container.read(profilePhotoControllerProvider).busy, isFalse);
    });

    testWidgets('removal needs confirmation', (t) async {
      await open(t, count: 2);
      await t.tap(find.byTooltip('2. fotoğrafı sil'));
      await t.pumpAndSettle();
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(photos.removed, isEmpty);
      await t.tap(find.byTooltip('2. fotoğrafı sil'));
      await t.pumpAndSettle();
      await t.tap(find.text('Fotoğrafı sil'));
      await t.pumpAndSettle();
      expect(photos.removed, ['a:p1']);
    });

    testWidgets('approved photos carry no label', (t) async {
      // A missing face matters only on the first photo.
      checks = [PhotoCheck.ok, PhotoCheck.noFace];
      await open(t, count: 2);
      expect(find.text('Yüz görünmüyor'), findsNothing);
      checks = [PhotoCheck.noFace, PhotoCheck.ok];
      container.invalidate(photoChecksProvider);
      await t.pumpAndSettle();
      expect(find.text('Yüz görünmüyor'), findsOneWidget);
      expect(find.textContaining('avatarın görünür'), findsOneWidget);
    });

    testWidgets('a hidden photo says why', (t) async {
      checks = [PhotoCheck.review, PhotoCheck.rejected, PhotoCheck.pending];
      await open(t, count: 3);
      for (final label in ['İnceleniyor', 'Uygun değil', 'Bekliyor']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.textContaining('Silip başkasını'), findsOneWidget);
      expect(find.textContaining('onaylanana kadar'), findsOneWidget);
    });

    testWidgets('strangers see nothing until the member says so', (t) async {
      await open(t, count: 1);
      SwitchListTile choice() => t.widget(find.byType(SwitchListTile));
      expect(choice().value, isFalse);
      await t.tap(find.byType(SwitchListTile));
      await t.pumpAndSettle();
      expect(choices.saved.single.toFirestore(),
          {'uid': 'a', 'photoInDiscovery': true});
      expect(choice().value, isTrue);
      choices.fail = true;
      await t.tap(find.byType(SwitchListTile));
      await t.pumpAndSettle();
      expect(choice().value, isTrue);
      expect(find.textContaining('kaydedilemedi'), findsOneWidget);
    });

    testWidgets('a full gallery cannot grow', (t) async {
      await open(t, count: maximumProfilePhotos);
      await t.tap(find.text('Fotoğraf ekle'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(photos.added, isEmpty);
    });
  });
}

class _Checks implements PhotoCheckApi {
  _Checks(this.now);
  final List<PhotoCheck> Function() now;
  @override
  Future<List<PhotoCheck>> own() async => now();
}

class _Choices implements ProfileRepository {
  final saved = <UserPreferences>[];
  bool fail = false;
  @override
  Future<UserPreferences?> getPreferences(String uid) async => saved.lastOrNull;
  @override
  Future<void> updatePreferences(UserPreferences preferences) async {
    if (fail) throw const ProfileFailure('networkError');
    saved.add(preferences);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
