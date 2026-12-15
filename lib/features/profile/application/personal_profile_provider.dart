import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../safety/application/safety_controller.dart';
import '../domain/profile_repository.dart';
import '../domain/user_profile.dart';
import 'profile_setup_controller.dart';

final personalProfileProvider =
    FutureProvider.autoDispose<UserProfile?>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (auth.status != AuthStatus.authenticated || auth.user == null) return null;
  final profile =
      await ref.watch(profileRepositoryProvider).getProfile(auth.user!.id);
  if (profile != null && profile.uid != auth.user!.id) {
    throw const ProfileFailure('loadFailed');
  }
  return profile;
});

final personalBlocksProvider =
    FutureProvider.autoDispose<Set<String>>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (auth.status != AuthStatus.authenticated || auth.user == null) return {};
  return ref.watch(safetyRepositoryProvider).getBlockedUserIds(auth.user!.id);
});

List<List<String>?> profileAnswers(UserProfile p) => [
      p.personalityTraits,
      p.freeTimePreferences,
      p.attractionPreferences,
      p.datePreferences,
      p.conversationStyles,
      p.lifeGoals,
      p.weekendStyles,
      p.musicPreferences,
      p.travelStyles,
      p.connectionValues,
    ];

const profileAnswerFields = [
  'personalityTraits',
  'freeTimePreferences',
  'attractionPreferences',
  'datePreferences',
  'conversationStyles',
  'lifeGoals',
  'weekendStyles',
  'musicPreferences',
  'travelStyles',
  'connectionValues',
];
