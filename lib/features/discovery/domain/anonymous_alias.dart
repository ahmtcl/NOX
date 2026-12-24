const _firstTr = [
  'Sakin', 'Meraklı', 'Gizemli', 'Neşeli', 'Cesur', 'Parlak', 'Sessiz', //
  'Uzak', 'Derin', 'Ilık', 'Gümüş', 'Mavi', 'Kadife', 'Özgür', 'İnce', 'Rüya'
];
const _secondTr = [
  'Yıldız', 'Dalga', 'Rüzgâr', 'Ay', 'Kıvılcım', 'Fener', 'Liman', //
  'Orman', 'Nehir', 'Bulut', 'Melodi', 'Pusula', 'Gölge', 'Ada', 'Işık', 'Şafak'
];
const _firstEn = [
  'Calm', 'Curious', 'Mystic', 'Joyful', 'Brave', 'Bright', 'Quiet', //
  'Distant', 'Deep', 'Warm', 'Silver', 'Blue', 'Velvet', 'Free', 'Gentle',
  'Dream'
];
const _secondEn = [
  'Star', 'Wave', 'Wind', 'Moon', 'Spark', 'Lantern', 'Harbor', //
  'Forest', 'River', 'Cloud', 'Melody', 'Compass', 'Shadow', 'Island', 'Light',
  'Dawn'
];

// FNV-1a, so the nickname never changes between devices or releases.
int _hash(String uid) {
  var hash = 0x811c9dc5;
  for (final unit in uid.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash;
}

/// A stable NOX nickname shown until two people reveal themselves. It tells
/// anonymous matches apart without exposing a name or the account id.
String anonymousAlias(String uid, {bool turkish = true}) {
  final (tone, motif) = anonymousMark(uid);
  return '${(turkish ? _firstTr : _firstEn)[tone]} '
      '${(turkish ? _secondTr : _secondEn)[motif]}';
}

/// Positions of the nickname's two words, for drawing the matching emblem.
(int tone, int motif) anonymousMark(String uid) {
  final hash = _hash(uid);
  return (
    (hash >> 4) % _firstTr.length,
    (hash >> 12) % _secondTr.length,
  );
}
