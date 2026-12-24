import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nox/features/discovery/domain/member_avatar.dart';
import 'package:nox/features/discovery/domain/public_profile.dart';
import 'package:nox/features/profile/domain/user_profile.dart';

void main() {
  test('private profile maps only approved discovery fields', () {
    final privateProfile = UserProfile(
      uid: 'u1',
      birthDate: DateTime(1999, 8, 26),
      city: 'Ankara',
      personalityTraits: const ['curious'],
      personalAnswer: 'A private answer',
    );
    final data = PublicProfile.fromPrivateProfile(privateProfile).toFirestore();
    expect(data['uid'], 'u1');
    expect(data['city'], 'Ankara');
    expect(data.containsKey('birthDate'), isFalse);
    expect(data.containsKey('email'), isFalse);
    expect(data.containsKey('personalAnswer'), isFalse);
    // The private answer must never turn into the public sentence.
    expect(data['sentence'], '');
  });

  test('the avatar is public and falls back to a stable character', () {
    final shared = PublicProfile.fromPrivateProfile(
        const UserProfile(uid: 'u1', avatar: 'owl'));
    expect(shared.toFirestore()['avatar'], 'owl');
    expect(PublicProfile.fromFirestore(shared.toFirestore()).avatar, 'owl');
    expect(avatarOf('u1', 'owl'), 'owl');
    expect(memberAvatars, contains(avatarOf('u1', null)));
    expect(avatarOf('u1', 'https://x'), avatarOf('u1', null));
  });

  test('the avatar list is the same in the app, the rules and the server', () {
    for (final path in ['firestore.rules', 'functions/reveal.js']) {
      final source = File(path).readAsStringSync().replaceAll(' ', '');
      expect(source, contains("['${memberAvatars.join("','")}']"),
          reason: path);
    }
  });

  test('only a shareable sentence reaches the public profile', () {
    String? shared(String text) =>
        PublicProfile.fromPrivateProfile(UserProfile(uid: 'u1', sentence: text))
            .sentence;
    expect(shared(' Gece 3, mutfak, 2 kahve. '), 'Gece 3, mutfak, 2 kahve.');
    expect(shared('En sevdiğim film 2001.'), 'En sevdiğim film 2001.');
    for (final contact in [
      'Beni bul @ece',
      'https://ornek.com',
      'ece.com.tr',
      '0532 111 22 33',
      '+90 (532) 111-22-33',
      'x' * 101
    ]) {
      expect(shared(contact), '', reason: contact);
    }
  });

  test('missing optional public fields remain absent after serialization', () {
    final data = const PublicProfile(uid: 'u1').toFirestore();
    expect(data, {'uid': 'u1', 'discoveryEnabled': true});
  });
}
