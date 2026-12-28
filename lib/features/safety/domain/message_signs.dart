/// What a message may need a word about.
enum MessageSign { rude, money, link }

/// Looks for signs with a fixed list, on the phone alone: nothing is sent
/// anywhere or stored. It misses things and errs, so it only ever asks.
Set<MessageSign> messageSigns(String text) {
  final raw = _lower(text);
  final words = ' ${_fold(raw).replaceAll(_gaps, ' ').trim()} ';
  // Letters written apart: "a.m.k", "s i k t i r".
  final joined =
      words.replaceAllMapped(_apart, (m) => ' ${m[0]!.replaceAll(' ', '')} ');
  // Turkish letters matter here: "sık" is often, "piç" is not a picture.
  final exact = ' ${raw.replaceAll(_exactGaps, ' ').trim()} ';
  return {
    if (_rude.hasMatch(words) ||
        _rude.hasMatch(joined) ||
        _rudeExact.hasMatch(exact) ||
        _threat.hasMatch(words))
      MessageSign.rude,
    if (_iban.hasMatch(text) || _money.hasMatch(words)) MessageSign.money,
    if (_link.hasMatch(raw)) MessageSign.link,
  };
}

String _lower(String text) =>
    text.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

const _letters = {
  'ş': 's',
  'ç': 'c',
  'ğ': 'g',
  'ö': 'o',
  'ü': 'u',
  'ı': 'i',
  'â': 'a',
  'î': 'i',
  'û': 'u',
  '@': 'a',
  r'$': 's',
};
String _fold(String text) => text
    .split('')
    .map((c) => _letters[c] ?? c)
    .join()
    // Digits standing in for letters, inside a word only.
    .replaceAllMapped(_digits,
        (m) => const {'0': 'o', '1': 'i', '3': 'e', '4': 'a'}[m[0]] ?? m[0]!)
    .replaceAllMapped(_stretched, (m) => m[1]!);

final _digits =
    RegExp(r'(?<=[a-z])[0134](?=[a-z])|(?<![0-9])[0134](?=[a-z]{2})');
final _stretched = RegExp(r'([a-z])\1{2,}');
final _gaps = RegExp(r'[^a-z0-9]+');
final _exactGaps = RegExp(r'[^a-zçğıöşü0-9]+');
final _apart = RegExp(r'(?<= )(?:[a-z] ){2,}[a-z](?= )');

RegExp _starts(List<String> words) => RegExp(' (?:${words.join('|')})');

final _rude = _starts(const [
  // Beginnings of words; endings vary in Turkish.
  'orospu', 'oruspu', 'pezevenk', 'yavsak', 'serefsiz', 'haysiyetsiz',
  'kaltak', 'surtuk', 'gavat', 'kahpe', 'fahise', 'amcik', 'amina koy',
  'yarrak', 'gerizekal', 'geri zekal', 'gerzek', 'embesil', 'dangalak',
  'hassiktir', 'siktir', 'gotveren', 'ibne',
  // Said to someone; about oneself they are harmless.
  'aptalsin', 'salaksin', 'malsin', 'manyaksin', 'cirkinsin', 'igrencsin',
  'eziksin', 'zavallisin', 'beyinsiz',
  'nude at', 'nude gonder', 'nudes ', 'ciplak foto', 'send nude',
  'fuck', 'motherfuck', 'bitch', 'whore', 'slut ', 'asshole', 'cunt',
  'faggot', 'retard ', 'retarded',
  // Whole words.
  '(?:amk|amq|aq|awk) ',
]);
final _rudeExact = _starts(const [
  'siktir',
  'siktiğ',
  'sikerim',
  'sikey',
  'sikiy',
  'sikik',
  'sikiş',
  'amına ',
  'amını ',
  'götünü ',
  'götlek',
  '(?:oç|piç|piçsin|piçler|piçi) ',
]);
final _threat = _starts(const [
  'gebert',
  'geberirsin',
  'geber ',
  'seni oldur',
  'oldururum',
  'oldurecegim',
  'seni bulurum',
  'seni bulacagim',
  'evini biliyorum',
  'nerede yasadigini biliyorum',
  'nerede oturdugunu biliyorum',
  'pisman ederim',
  'pisman edecegim',
  'seni doverim',
  'seni dovecegim',
  'seni mahvede',
  'kendini oldur',
  'kill you',
  'i will find you',
]);
final _iban = RegExp(r'\bTR\s?\d{2}(?:\s?\d){22}\b', caseSensitive: false);
final _money = _starts(const [
  'iban',
  'papara',
  'payfix',
  'western union',
  'usdt',
  'borc ver',
  'borc para',
  'para gonder',
  'para yolla',
  'para at(?:ar|sana|abil)',
  'para lazim',
  'paraya ihtiyac',
  'havale (?:yap|at|gonder)',
  'hediye karti',
  'kripto yatirim',
  'bitcoin yatirim',
  'yatirim firsat',
  'gift card',
  'send (?:me )?money',
  'lend me',
]);
final _link = RegExp(r'https?://|\bwww\.'
    r'|\b[a-z0-9-]+\.(?:com|net|org|xyz|link|site|online|shop|club|info)\b'
    r'|\b[a-z0-9-]+\.(?:me|io|co|app|ly|gg|gl|ru|tk|top|tr)/');
