import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/core/localization/app_localizations.dart';
import 'package:nox/core/theme/nox_theme.dart';
import 'package:nox/core/widgets/nox_avatar.dart';
import 'package:nox/features/auth/application/auth_controller.dart';
import 'package:nox/features/auth/domain/auth_user.dart';
import 'package:nox/features/discovery/application/discovery_controller.dart';
import 'package:nox/features/discovery/application/discovery_photo_controller.dart';
import 'package:nox/features/discovery/data/discovery_photo_api.dart';
import 'package:nox/features/discovery/domain/member_guess.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/discovery/presentation/discovery_page.dart';
import 'package:nox/features/interest/application/interest_controller.dart';
import 'package:nox/features/interest/data/callable_interest_repository.dart';
import 'package:nox/features/interest/domain/interaction.dart';
import 'package:nox/features/interest/domain/interest_repository.dart';
import 'package:nox/features/match/domain/match.dart';
import 'package:nox/features/match/presentation/match_celebration.dart';
import 'package:nox/features/premium/application/membership_controller.dart';
import 'package:nox/features/premium/domain/membership.dart';
import 'package:nox/features/profile/application/personal_profile_provider.dart';
import 'package:nox/features/profile/domain/profile_setup_catalog.dart';

import 'membership_test.dart' show FakeMembershipApi;

final _pixel = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl6AgsAAAAASUVORK5CYII=');

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
      AuthUser(id: 'me', email: 'me@test.invalid', emailVerified: true));
}

class _People extends DiscoveryController {
  _People(this.people);
  final List<PublicProfile> people;
  @override
  Future<List<PublicProfile>> build() async => people;
}

/// Follows the server's rules.
class _Photos implements DiscoveryPhotoApi {
  _Photos(this.answer);
  final String? answer;
  final asked = <String>[];
  bool fails = false, down = false;
  List<String> missed = [];
  bool isOpen = false, first = false;
  Completer<void>? wait;

  DiscoveryPhoto get _now => DiscoveryPhoto(
      clarity: isOpen
          ? PhotoClarity.clear
          : missed.isEmpty
              ? PhotoClarity.frosted
              : PhotoClarity.half,
      bytes: _pixel,
      missed: [...missed],
      first: first);

  @override
  Future<DiscoveryPhoto> look(String uid) async =>
      down ? throw Exception('down') : _now;
  @override
  Future<DiscoveryPhoto> guess(
      String uid, String question, String option) async {
    asked.add('$uid $question $option');
    await wait?.future;
    if (fails) throw Exception('offline');
    if (option == answer) {
      first = missed.isEmpty;
      isOpen = true;
    } else {
      missed.add(option);
      isOpen = missed.length > 1;
    }
    return _now;
  }

  @override
  Future<DiscoveryPhoto> open(String uid) async {
    asked.add('$uid open');
    isOpen = true;
    return _now;
  }
}

class _Interests implements AtomicInterestRepository {
  final sent = <Interaction>[];
  @override
  Future<NoxMatch?> submitWithMatch(Interaction item) async {
    sent.add(item);
    return NoxMatch(userAUid: 'me', userBUid: item.toUid, guessedFirst: true);
  }

  @override
  Future<IncomingInterestSummary> incomingSummary(String uid) async =>
      const IncomingInterestSummary();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _ada = PublicProfile(
    uid: 'ada',
    displayName: 'Ada',
    age: 27,
    city: 'İzmir',
    sentence: 'Haritasız gezerim.',
    photo: true,
    datePreferences: ['coffee']);

void main() {
  final l = AppLocalizations(const Locale('tr'));
  final guess = guessAbout(_ada)!;
  final wrong = guess.options.where((id) => id != guess.answer).toList();
  late _Photos photos;
  late _Interests interests;

  Future<void> open(WidgetTester t,
      {PublicProfile person = _ada,
      Size size = const Size(390, 844),
      double scale = 1,
      bool down = false}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    photos = _Photos(guessAbout(person)?.answer)..down = down;
    interests = _Interests();
    await t.pumpWidget(ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_Auth.new),
          discoveryControllerProvider.overrideWith(() => _People([person])),
          discoveryPhotoApiProvider.overrideWithValue(photos),
          interestRepositoryProvider.overrideWithValue(interests),
          personalProfileProvider.overrideWith((_) async => null),
          membershipApiProvider.overrideWithValue(
              FakeMembershipApi(() async => const Membership())),
        ],
        child: MaterialApp(
            theme: NoxTheme.dark,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: const DiscoveryPage())));
    await t.pumpAndSettle();
  }

  Future<void> pick(WidgetTester t, String option) async {
    await t.tap(find.text(l.profileOption(option)));
    await t.pumpAndSettle();
  }

  Finder state(String clarity) =>
      find.bySemanticsLabel(RegExp(l.photoState(clarity)));

  testWidgets('a right first guess opens the photo', (t) async {
    final semantics = t.ensureSemantics();
    await open(t);
    expect(find.byType(NoxAvatar), findsNothing);
    expect(find.text('Haritasız gezerim.'), findsOneWidget);
    expect(find.text('Bil, yüzümü gör.'), findsOneWidget);
    expect(state('frosted'), findsOneWidget);
    await pick(t, guess.answer);
    expect(photos.asked, ['ada firstDate ${guess.answer}']);
    expect(find.text('İlk tahminde bildin!'), findsOneWidget);
    expect(state('frosted'), findsNothing);
    expect(interests.sent, isEmpty);
    semantics.dispose();
  });

  testWidgets('a miss clears half and leaves two options', (t) async {
    final semantics = t.ensureSemantics();
    await open(t);
    await pick(t, wrong.first);
    expect(find.text('Bu değildi. Bir hakkın daha var.'), findsOneWidget);
    expect(state('half'), findsOneWidget);
    // The tried option is gone for good.
    await pick(t, wrong.first);
    expect(photos.asked, hasLength(1));
    await pick(t, guess.answer);
    expect(find.text('İkincide bildin!'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a second miss opens the photo and tells the answer', (t) async {
    await open(t);
    await pick(t, wrong.first);
    await pick(t, wrong.last);
    expect(find.text(l.guessWrong), findsOneWidget);
    expect(
        find.textContaining(l.profileOption(guess.answer), findRichText: true),
        findsOneWidget);
  });

  testWidgets('swiping needs no guess, and a match tells of theirs', (t) async {
    await open(t);
    await t.drag(find.text('Ada, 27'), const Offset(320, 0));
    await t.pumpAndSettle();
    expect(interests.sent.single.type, InteractionType.like);
    expect(photos.asked, isEmpty);
    expect(find.byType(MatchCelebration), findsOneWidget);
    expect(find.text('Seni ilk tahminde bildi'), findsOneWidget);
  });

  testWidgets('with nothing to guess a button shows the photo', (t) async {
    await open(t,
        person:
            const PublicProfile(uid: 'bos', displayName: 'Ece', photo: true));
    await t.tap(find.text('Fotoğrafı Gör'));
    await t.pumpAndSettle();
    expect(photos.asked, ['bos open']);
    expect(find.text('Fotoğrafı Gör'), findsNothing);
  });

  testWidgets('a guess that is not sent costs nothing; two taps send one',
      (t) async {
    await open(t);
    photos.fails = true;
    await pick(t, guess.answer);
    expect(find.text(l.guessFailed), findsOneWidget);
    expect(find.text('Bil, yüzümü gör.'), findsOneWidget);
    photos
      ..fails = false
      ..wait = Completer();
    for (var i = 0; i < 2; i++) {
      await t.tap(find.text(l.profileOption(guess.answer)));
      await t.pump();
    }
    expect(photos.asked, hasLength(2));
    photos.wait!.complete();
    await t.pumpAndSettle();
    expect(find.text('İlk tahminde bildin!'), findsOneWidget);
  });

  testWidgets('without a photo to load the character stands in', (t) async {
    await open(t, down: true);
    expect(find.byType(NoxAvatar), findsWidgets);
    await pick(t, guess.answer);
    expect(photos.asked, isEmpty);
    expect(find.text(l.guessRight), findsOneWidget);
  });

  for (final (size, scale) in [
    (const Size(320, 568), 2.0),
    (const Size(360, 640), 1.0)
  ]) {
    testWidgets('fits $size at $scale', (t) async {
      await open(t, size: size, scale: scale);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text(l.profileOption(wrong.first)));
      await t.pumpAndSettle();
      await pick(t, wrong.first);
      expect(t.takeException(), isNull);
    });
  }

  test('the server knows the same questions and options', () {
    final server =
        jsonDecode(File('functions/answer-ids.json').readAsStringSync())
            as Map<String, dynamic>;
    final asked =
        publicAnswers(const PublicProfile(uid: 'a')).keys.map((q) => q.name);
    expect(server.keys.toSet(), asked.toSet());
    for (final step in profileQuestions) {
      if (!server.containsKey(step.question.name)) continue;
      expect((server[step.question.name] as Map)['options'],
          [for (final choice in step.choices) choice.id]);
    }
  });

  test('replies carry the clarity, and the first-guess note comes through',
      () async {
    final requests = <Object?>[];
    final api = CallableDiscoveryPhotoApi(invoke: (data) async {
      requests.add(data);
      return {
        'level': 'half',
        'missed': ['museum'],
        'first': false,
        'bytes': base64Encode(_pixel)
      };
    });
    final photo = await api.guess('ada', 'firstDate', 'museum');
    expect(photo.clarity, PhotoClarity.half);
    expect(photo.missed, ['museum']);
    expect(photo.bytes, _pixel);
    await api.look('ada');
    await api.open('ada');
    expect(requests, [
      {'uid': 'ada', 'question': 'firstDate', 'option': 'museum'},
      {'uid': 'ada'},
      {'uid': 'ada', 'open': true}
    ]);
    final interest = CallableInterestRepository(
        invoke: (name, _) async => name == 'getIncomingInterests'
            ? {
                'items': [
                  {'fromUid': 'b', 'type': 'like', 'guessedFirst': true},
                  {'fromUid': 'c', 'type': 'like'}
                ],
                'nextCursor': null
              }
            : {
                'match': {
                  'id': 'a_b',
                  'userAUid': 'a',
                  'userBUid': 'b',
                  'status': 'active'
                },
                'guessedFirst': true
              });
    expect(
        (await interest.getIncomingInteractions('a'))
            .items
            .map((i) => i.guessedFirst),
        [true, false]);
    final match = await interest.submitWithMatch(const Interaction(
        fromUid: 'a', toUid: 'b', type: InteractionType.like));
    expect(match!.guessedFirst, isTrue);
  });
}
