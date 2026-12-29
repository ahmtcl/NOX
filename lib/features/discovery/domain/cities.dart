/// "İzmir’de", "Muş’ta": where something happens, in Turkish.
String inCity(String name) {
  final letters = name.toLowerCase();
  final vowel = RegExp('[aıoueiöüâ]').allMatches(letters).last[0]!;
  final hard = 'fstkçşhp'.contains(letters[letters.length - 1]);
  return '$name’${hard ? 't' : 'd'}${'aıouâ'.contains(vowel) ? 'a' : 'e'}';
}

/// The 81 provinces of Türkiye by id. The ids and the matching below are the
/// same as in functions/cities.js, which also knows where they are.
const turkishCities = <String, String>{
  'adana': 'Adana',
  'adiyaman': 'Adıyaman',
  'afyonkarahisar': 'Afyonkarahisar',
  'agri': 'Ağrı',
  'aksaray': 'Aksaray',
  'amasya': 'Amasya',
  'ankara': 'Ankara',
  'antalya': 'Antalya',
  'ardahan': 'Ardahan',
  'artvin': 'Artvin',
  'aydin': 'Aydın',
  'balikesir': 'Balıkesir',
  'bartin': 'Bartın',
  'batman': 'Batman',
  'bayburt': 'Bayburt',
  'bilecik': 'Bilecik',
  'bingol': 'Bingöl',
  'bitlis': 'Bitlis',
  'bolu': 'Bolu',
  'burdur': 'Burdur',
  'bursa': 'Bursa',
  'canakkale': 'Çanakkale',
  'cankiri': 'Çankırı',
  'corum': 'Çorum',
  'denizli': 'Denizli',
  'diyarbakir': 'Diyarbakır',
  'duzce': 'Düzce',
  'edirne': 'Edirne',
  'elazig': 'Elazığ',
  'erzincan': 'Erzincan',
  'erzurum': 'Erzurum',
  'eskisehir': 'Eskişehir',
  'gaziantep': 'Gaziantep',
  'giresun': 'Giresun',
  'gumushane': 'Gümüşhane',
  'hakkari': 'Hakkâri',
  'hatay': 'Hatay',
  'igdir': 'Iğdır',
  'isparta': 'Isparta',
  'istanbul': 'İstanbul',
  'izmir': 'İzmir',
  'kahramanmaras': 'Kahramanmaraş',
  'karabuk': 'Karabük',
  'karaman': 'Karaman',
  'kars': 'Kars',
  'kastamonu': 'Kastamonu',
  'kayseri': 'Kayseri',
  'kilis': 'Kilis',
  'kirikkale': 'Kırıkkale',
  'kirklareli': 'Kırklareli',
  'kirsehir': 'Kırşehir',
  'kocaeli': 'Kocaeli',
  'konya': 'Konya',
  'kutahya': 'Kütahya',
  'malatya': 'Malatya',
  'manisa': 'Manisa',
  'mardin': 'Mardin',
  'mersin': 'Mersin',
  'mugla': 'Muğla',
  'mus': 'Muş',
  'nevsehir': 'Nevşehir',
  'nigde': 'Niğde',
  'ordu': 'Ordu',
  'osmaniye': 'Osmaniye',
  'rize': 'Rize',
  'sakarya': 'Sakarya',
  'samsun': 'Samsun',
  'siirt': 'Siirt',
  'sinop': 'Sinop',
  'sivas': 'Sivas',
  'sanliurfa': 'Şanlıurfa',
  'sirnak': 'Şırnak',
  'tekirdag': 'Tekirdağ',
  'tokat': 'Tokat',
  'trabzon': 'Trabzon',
  'tunceli': 'Tunceli',
  'usak': 'Uşak',
  'van': 'Van',
  'yalova': 'Yalova',
  'yozgat': 'Yozgat',
  'zonguldak': 'Zonguldak',
};

/// Former and everyday names, and well-known centres named after no province.
const cityAliases = <String, String>{
  'afyon': 'afyonkarahisar',
  'antep': 'gaziantep',
  'urfa': 'sanliurfa',
  'maras': 'kahramanmaras',
  'icel': 'mersin',
  'izmit': 'kocaeli',
  'adapazari': 'sakarya',
  'antakya': 'hatay',
  'dersim': 'tunceli',
};

const _plain = {
  'ı': 'i',
  'ş': 's',
  'ğ': 'g',
  'ü': 'u',
  'ö': 'o',
  'ç': 'c',
  'â': 'a',
  'î': 'i',
  'û': 'u'
};

String _letters(String text) => text
    .replaceAll('İ', 'i')
    .replaceAll('I', 'ı')
    .toLowerCase()
    .split('')
    .map((c) => _plain[c] ?? c)
    .join()
    .replaceAll(RegExp('[^a-z]'), '');

/// The province in what a member typed, such as "Kadıköy / istanbul".
String? cityId(String? typed) {
  for (final part in (typed ?? '').split(RegExp(r'[,/()\-]'))) {
    final letters = _letters(part);
    final id = cityAliases[letters] ?? letters;
    if (turkishCities.containsKey(id)) return id;
  }
  return null;
}

/// Province names for a search, those starting with it first.
Iterable<String> citiesMatching(String typed) {
  final letters = _letters(typed);
  if (letters.isEmpty) return const [];
  final ids = turkishCities.keys;
  return [
    ...ids.where((id) => id.startsWith(letters)),
    ...ids.where((id) => id.indexOf(letters) > 0)
  ].map((id) => turkishCities[id]!);
}
