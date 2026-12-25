import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/core/widgets/nox_verified.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/moderation/presentation/selfie_review_page.dart';
import 'package:nox/features/profile/application/personal_profile_provider.dart';
import 'package:nox/features/profile/application/profile_photo_controller.dart';
import 'package:nox/features/verification/application/verification_controller.dart';
import 'package:nox/features/verification/data/verification_api.dart';
import 'package:nox/features/verification/presentation/verification_page.dart';

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'a', email: 'a@example.com', emailVerified: true));
}

final _picture = img.encodePng(img.Image(width: 3, height: 4));

class FakeVerificationApi implements VerificationApi {
  var state = const Verification(VerificationStatus.none);
  var items = <WaitingSelfie>[];
  var photos = 2;
  final gone = <String>{}, sent = <Object>[];
  VerificationFailure? startFailure, submitFailure, listFailure, decideFailure;

  @override
  Future<Verification> own() async => state;
  @override
  Future<SelfiePose> start() async {
    if (startFailure != null) throw startFailure!;
    return const SelfiePose(3, 'cheek');
  }

  @override
  Future<void> submit(Uint8List selfie) async {
    if (submitFailure != null) throw submitFailure!;
    sent.add(selfie.length);
    state = const Verification(VerificationStatus.waiting);
  }

  @override
  Future<({int total, List<WaitingSelfie> items})> waiting() async {
    if (listFailure != null) throw listFailure!;
    return (total: items.length, items: items);
  }

  @override
  Future<SelfieComparison?> comparison(String uid) async => gone.contains(uid)
      ? null
      : SelfieComparison(ComparedPhoto('selfie-$uid', _picture),
          [for (var i = 0; i < photos; i++) ComparedPhoto('p$i', _picture)]);
  @override
  Future<void> decide(String uid, SelfieComparison shown,
      {String? reason}) async {
    if (decideFailure != null) throw decideFailure!;
    sent.add('$uid ${shown.selfie.sha} ${shown.photos.length} $reason');
  }
}

const _deniz = WaitingSelfie(
    uid: 'd', pose: SelfiePose(4, 'chin'), name: 'Deniz', age: 30);
const _arda =
    WaitingSelfie(uid: 'r', pose: SelfiePose(1, 'head'), name: 'Arda');

void main() {
  late FakeVerificationApi api;
  late Future<Uint8List?> Function() camera;
  setUp(() {
    api = FakeVerificationApi()..items = [_deniz, _arda];
    camera = () async => _picture;
  });

  Future<void> open(WidgetTester t, Widget page) async {
    await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          personalProfileProvider.overrideWith((_) async => null),
          verificationApiProvider.overrideWithValue(api),
          selfieCameraProvider.overrideWithValue(() => camera()),
          photoPreparerProvider.overrideWithValue((bytes) async => bytes),
        ],
        child: MaterialApp(
            theme: NoxTheme.dark,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: page)));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) async {
    await t.ensureVisible(find.text(text));
    await t.tap(find.text(text));
    await t.pumpAndSettle();
  }

  group('member', () {
    testWidgets('pose, selfie, a look at it, then the wait', (t) async {
      await open(t, const VerificationPage());
      await tap(t, 'Başla');
      expect(
          find.text('Elini yanağının yanında tut ve parmaklarınla 3 göster.'),
          findsOneWidget);
      await tap(t, 'Özçekim yap');
      expect(api.sent, isEmpty);
      await tap(t, 'Gönder');
      expect(api.sent, [_picture.length]);
      expect(find.text('Özçekimin bizde'), findsOneWidget);
      expect(find.text('Başla'), findsNothing);
    });

    testWidgets('cancelling the camera keeps the pose', (t) async {
      camera = () async => null;
      await open(t, const VerificationPage());
      await tap(t, 'Başla');
      await tap(t, 'Özçekim yap');
      expect(find.text('Özçekim yap'), findsOneWidget);
    });

    testWidgets('a camera that does not open says so', (t) async {
      camera = () async => throw Exception('denied');
      await open(t, const VerificationPage());
      await tap(t, 'Başla');
      await tap(t, 'Özçekim yap');
      expect(find.textContaining('Kamera açılamadı'), findsOneWidget);
    });

    testWidgets('without a face another picture; too late, another pose',
        (t) async {
      api.submitFailure = const VerificationFailure('face');
      await open(t, const VerificationPage());
      await tap(t, 'Başla');
      await tap(t, 'Özçekim yap');
      await tap(t, 'Gönder');
      expect(find.textContaining('tek ve net bir yüz'), findsOneWidget);
      api.submitFailure = const VerificationFailure('expired');
      await tap(t, 'Özçekim yap');
      await tap(t, 'Gönder');
      expect(find.textContaining('Süre doldu'), findsOneWidget);
      expect(find.text('Başla'), findsOneWidget);
    });

    testWidgets('a lost connection keeps the picture', (t) async {
      api.submitFailure = const VerificationFailure('unavailable');
      await open(t, const VerificationPage());
      await tap(t, 'Başla');
      await tap(t, 'Özçekim yap');
      await tap(t, 'Gönder');
      api.submitFailure = null;
      await tap(t, 'Gönder');
      expect(api.sent, hasLength(1));
    });

    testWidgets('it asks for an approved photo first', (t) async {
      api.startFailure = const VerificationFailure('photo');
      await open(t, const VerificationPage());
      await tap(t, 'Başla');
      expect(find.textContaining('onaylanmış bir fotoğraf'), findsOneWidget);
    });

    testWidgets('a refusal explains itself; the mark needs nothing more',
        (t) async {
      api.state =
          const Verification(VerificationStatus.rejected, reason: 'pose');
      await open(t, const VerificationPage());
      expect(find.textContaining('istenen hareketi'), findsOneWidget);
      expect(find.text('Başla'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      api.state = const Verification(VerificationStatus.verified);
      await open(t, const VerificationPage());
      expect(find.text('Doğrulandın'), findsOneWidget);
      expect(find.text('Başla'), findsNothing);
    });
  });

  testWidgets('the way in says where it stands and leaves with the mark',
      (t) async {
    for (final (status, label) in const [
      (VerificationStatus.none, 'Profilini doğrula'),
      (VerificationStatus.waiting, 'Doğrulama inceleniyor'),
      (VerificationStatus.changed, 'İşaretini yenile'),
      (VerificationStatus.verified, null),
    ]) {
      api.state = Verification(status);
      await t.pumpWidget(const SizedBox());
      await open(t, const Scaffold(body: VerificationPill()));
      expect(find.byType(NoxVerified),
          label == null ? findsNothing : findsOneWidget);
      if (label != null) expect(find.text(label), findsOneWidget);
    }
  });

  group('administrator', () {
    testWidgets('gives the mark for exactly what is shown, after asking',
        (t) async {
      await open(t, const SelfieReviewPage());
      expect(find.text('2 doğrulama bekliyor'), findsOneWidget);
      expect(find.textContaining('çenenin altında'), findsOneWidget);
      await tap(t, 'Onayla');
      expect(api.sent, isEmpty);
      await tap(t, 'İşareti ver');
      expect(api.sent, ['d selfie-d 2 null']);
      expect(find.text('Arda'), findsOneWidget);
    });

    testWidgets('a refusal needs a reason', (t) async {
      await open(t, const SelfieReviewPage());
      await tap(t, 'Reddet');
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(api.sent, isEmpty);
      await tap(t, 'Reddet');
      await tap(t, 'Aynı kişi değil');
      expect(api.sent, ['d selfie-d 2 different']);
    });

    testWidgets('no approval without a photo to compare', (t) async {
      api.photos = 0;
      await open(t, const SelfieReviewPage());
      expect(find.textContaining('onaylı fotoğraf yok'), findsOneWidget);
      await tap(t, 'Onayla');
      expect(find.text('İşareti ver'), findsNothing);
      await tap(t, 'Reddet');
      expect(find.text('Yüz net değil'), findsOneWidget);
    });

    testWidgets('one that no longer waits is passed over', (t) async {
      api.gone.add('d');
      await open(t, const SelfieReviewPage());
      expect(find.text('Arda'), findsOneWidget);
      expect(find.text('1 doğrulama bekliyor'), findsOneWidget);
    });

    testWidgets('a failed save keeps the member; a refusal shows nothing',
        (t) async {
      api.decideFailure = const VerificationFailure('unavailable');
      await open(t, const SelfieReviewPage());
      await tap(t, 'Onayla');
      await tap(t, 'İşareti ver');
      expect(find.textContaining('Kaydedilemedi'), findsOneWidget);
      expect(find.text('Deniz, 30'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      api.listFailure = const VerificationFailure('accessDenied');
      await open(t, const SelfieReviewPage());
      expect(find.text('Bu ekranı açamazsın'), findsOneWidget);
      expect(find.text('Onayla'), findsNothing);
    });
  });

  testWidgets('the mark follows a verified name and survives a long one',
      (t) async {
    const long = 'Çok Uzun Bir İsim Yazmış Olan Üye Burada Duruyor';
    Widget name(bool verified) => Scaffold(
        body: SizedBox(
            width: 160,
            child: NoxName(long,
                verified: verified,
                maxLines: 1,
                overflow: TextOverflow.ellipsis)));
    await open(t, name(true));
    expect(t.takeException(), isNull);
    expect(t.getRect(find.byType(NoxVerified)).right, lessThanOrEqualTo(160));
    expect(find.bySemanticsLabel('Doğrulanmış profil'), findsOneWidget);
    await open(t, name(false));
    expect(find.byType(NoxVerified), findsNothing);
  });

  test('only the server can say so, and the app never writes it', () {
    expect(PublicProfile.fromFirestore(const {'uid': 'b'}).verified, isFalse);
    final marked =
        PublicProfile.fromFirestore(const {'uid': 'b', 'verified': true});
    expect(marked.verified, isTrue);
    expect(marked.toFirestore().containsKey('verified'), isFalse);
  });

  test('the api reads what the server sends', () async {
    final sent = <Map<String, dynamic>>[];
    final real = CallableVerificationApi(invoke: (name, data) async {
      sent.add(data);
      const photo = {'sha': 's', 'bytes': 'AQID'};
      return switch (name) {
        'getVerification' => {'status': 'rejected', 'reason': 'pose'},
        'startVerification' => {
            'pose': {'fingers': 2, 'place': 'head'}
          },
        'getVerificationReview' => {
            'selfie': photo,
            'photos': [photo]
          },
        _ => {'done': true},
      };
    });
    expect((await real.own()).reason, 'pose');
    expect((await real.start()).fingers, 2);
    final shown = (await real.comparison('b'))!;
    expect(shown.selfie.bytes, [1, 2, 3]);
    await real.decide('b', shown);
    expect(sent.last, {
      'uid': 'b',
      'selfie': 's',
      'photos': ['s']
    });
  });
}
