/// Longest sentence a member can put on their card. Keep in sync with
/// `sentence` in firestore.rules and functions/reveal.js.
const maximumSentenceLength = 100;

// Same patterns as `hasContact` in functions/reveal.js.
final _contact = RegExp(
    r'@|https?:|www\.|\.(com|net|org|me|io|app|tr)\b|(\d[\s().-]*){7,}',
    caseSensitive: false);

/// People meet before they know who they are, so the sentence strangers see
/// must not carry a way to find someone outside NOX.
bool sentenceHasContact(String text) => _contact.hasMatch(text);
