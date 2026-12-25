import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../auth/application/auth_controller.dart';
import '../../interest/application/incoming_interests_controller.dart';
import '../../interest/application/interest_controller.dart';
import '../../interest/domain/interaction.dart';
import '../../match/domain/match.dart';
import '../../match/presentation/match_celebration.dart';
import '../application/discovery_controller.dart';
import '../domain/public_profile.dart';

/// Answers someone who is already interested. They leave every list, and a
/// match is celebrated the same way as in discovery.
Future<void> answerInterest(BuildContext context, WidgetRef ref,
    PublicProfile person, InteractionType type) async {
  final l = AppLocalizations.of(context);
  final uid = ref.read(authControllerProvider).user?.id;
  if (uid == null) return;
  final result = await ref
      .read(interestControllerProvider.notifier)
      .sendWithMatch(Interaction(fromUid: uid, toUid: person.uid, type: type));
  if (!context.mounted) return;
  if (!result.sent) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l.discoveryError)));
    return;
  }
  ref.read(incomingInterestsControllerProvider.notifier).remove(person.uid);
  ref.read(discoveryControllerProvider.notifier).removeProfile(person.uid);
  ref.invalidate(incomingInterestSummaryProvider(uid));
  if (result.createdMatch != null) {
    showMatchCelebration(context, person, result.createdMatch!);
  } else if (type != InteractionType.pass) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l.incomingLikeLabel)));
  }
}

void showMatchCelebration(
        BuildContext context, PublicProfile other, NoxMatch match) =>
    showDialog<void>(
        context: context,
        useSafeArea: false,
        builder: (_) => MatchCelebration(
            otherUid: other.uid,
            name: other.nameOr(AppLocalizations.of(context).isTurkish),
            avatar: other.avatar,
            guessedFirst: match.guessedFirst,
            onViewMatches: () => context.go('/matches')));
