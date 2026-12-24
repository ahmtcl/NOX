import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef GuessKey = ({String uid, String otherUid});

/// What this member guessed about a match, by question. Kept on the device
/// only: the other person never learns it.
final profileGuessesProvider = AsyncNotifierProvider.autoDispose
    .family<ProfileGuesses, Map<String, String>, GuessKey>(ProfileGuesses.new);

class ProfileGuesses
    extends AutoDisposeFamilyAsyncNotifier<Map<String, String>, GuessKey> {
  String get _name => 'profile_guesses_${arg.uid}_${arg.otherUid}';

  @override
  Future<Map<String, String>> build(GuessKey arg) async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_name);
      if (saved != null)
        return Map<String, String>.from(jsonDecode(saved) as Map);
    } catch (_) {
      // Unreadable guesses only mean the game starts again.
    }
    return {};
  }

  Future<void> guess(String question, String option) async {
    final now = state.valueOrNull;
    if (now == null || now.containsKey(question)) return;
    final next = {...now, question: option};
    state = AsyncData(next);
    await (await SharedPreferences.getInstance())
        .setString(_name, jsonEncode(next));
  }
}
