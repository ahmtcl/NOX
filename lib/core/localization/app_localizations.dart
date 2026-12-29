import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../../features/interest/domain/interaction.dart';
import '../../features/discovery/domain/discovery_session.dart';
import '../../features/inbox/data/inbox_repository.dart';
import '../../features/moderation/data/report_api.dart';
import '../../features/notifications/data/push_messaging.dart';
import '../../features/premium/domain/membership.dart';
import '../../features/visibility/data/presence_repository.dart';
import '../../features/safety/domain/safety_models.dart';
import '../../features/standing/data/standing_repository.dart';

class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = [Locale('tr'), Locale('en')];
  static const localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    _NoxLocalizationsDelegate(),
  ];

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations)!;

  bool get isTurkish => locale.languageCode == 'tr';
  String get appName => 'NOX';
  String get brokenTitle =>
      isTurkish ? 'Bu ekran açılamadı' : 'This screen could not be opened';
  String get brokenBody => isTurkish
      ? 'Sorun bizden kaynaklanıyor, bilgilerin yerinde duruyor. Yeniden dene; olmazsa uygulamayı kapatıp aç.'
      : 'The problem is on our side and your data is safe. Try again, or close the app and open it once more.';
  String get brokenHome => isTurkish ? 'Keşfet’e dön' : 'Back to Discover';
  String get brokenPart =>
      isTurkish ? 'Bu bölüm gösterilemedi.' : 'This part could not be shown.';
  String get tagline => isTurkish
      ? 'Önce konuş. Bağ kur. Sonra gör.'
      : 'Talk first. Connect. Then reveal.';
  String get splashOrbit => 'DISCOVER • CONNECT • MATCH';
  String get splashDescriptor => 'SOCIAL DISCOVERY';
  String get splashEstablished => 'EST. 2026';
  String get authEditorialFirst => isTurkish ? 'Tanışmanın' : 'A new way';
  String get authEditorialSecond => isTurkish ? 'yeni hali.' : 'to connect.';
  String get skip => isTurkish ? 'Atla' : 'Skip';
  String get back => isTurkish ? 'Geri' : 'Back';
  String get next => isTurkish ? 'Devam et' : 'Continue';
  String get profileIdentityTitle =>
      isTurkish ? 'Seni biraz tanıyalım.' : 'Tell us who you are.';
  String get profileIdentityBody => isTurkish
      ? 'Adın, yaşın ve şehrin profilinde görünür. Avatarların cinsiyetine göre sunulur. Fotoğrafların gizlidir; ilkinin Keşfet’te görünmesine birazdan sen karar vereceksin.'
      : 'Your name, age and city are shown on your profile. Your avatars match your gender. Your photos are hidden; you will soon choose whether the first one shows in Discover.';
  String get profileNameLabel => isTurkish ? 'Adın' : 'Your name';
  String get profileBioLabel =>
      isTurkish ? 'Hakkında (isteğe bağlı)' : 'About you (optional)';
  String get profileBioHelp => isTurkish
      ? 'Bunu yalnızca eşleştiğin kişiler okur.'
      : 'Only your matches read this.';
  String get profileCityLabel =>
      isTurkish ? 'Şehrin (isteğe bağlı)' : 'Your city (optional)';
  String get profileGenderLabel => isTurkish ? 'Cinsiyetin' : 'Your gender';
  String profileGender(String id) => switch (id) {
        'woman' => isTurkish ? 'Kadın' : 'Woman',
        'man' => isTurkish ? 'Erkek' : 'Man',
        _ => 'Non-binary',
      };
  String get profilePreferenceLabel =>
      isTurkish ? 'Kimlerle tanışmak istersin?' : 'Who would you like to meet?';
  String genderPreference(String id) => switch (id) {
        'woman' => isTurkish ? 'Kadınlar' : 'Women',
        'man' => isTurkish ? 'Erkekler' : 'Men',
        _ => isTurkish ? 'Herkes' : 'Everyone',
      };
  String get profileBirthDateLabel =>
      isTurkish ? 'Doğum tarihin' : 'Your birth date';
  String get profileBirthDatePick =>
      isTurkish ? 'Doğum tarihini seç' : 'Choose your birth date';
  String get profileBirthDateHelp => isTurkish
      ? "NOX'u yalnızca 18 yaş ve üzeri kişiler kullanabilir. Doğum tarihin gizli kalır; diğerleri yalnızca yaşını görür."
      : 'NOX is for people aged 18 and over. Your birth date stays private; others only see your age.';
  String get profileBirthDateEditHelp => isTurkish
      ? 'Keşifte görünmek için doğum tarihini eklemelisin. Kaydettikten sonra değiştiremezsin. Diğerleri yalnızca yaşını görür.'
      : "Add your birth date to appear in discovery. You can't change it after saving. Others only see your age.";
  String birthDateConfirmTitle(String date) =>
      isTurkish ? 'Doğum tarihin $date mi?' : 'Were you born on $date?';
  String get birthDateConfirmBody => isTurkish
      ? 'Onayladıktan sonra değiştiremezsin.'
      : "You can't change it once you confirm.";
  String get birthDateConfirm => isTurkish ? 'Evet, doğru' : 'Yes, correct';
  String get birthDateCorrect => isTurkish ? 'Düzelt' : 'Change it';
  String get birthDateFailed => isTurkish
      ? 'Doğum tarihin onaylanamadı. Bağlantını kontrol edip tekrar dene.'
      : 'Your birth date could not be confirmed. Check your connection and try again.';
  String get profileUnderage => isTurkish
      ? "NOX'u kullanmak için 18 yaşında veya daha büyük olmalısın."
      : 'You must be 18 or older to use NOX.';
  String get startNox => isTurkish ? "NOX'a Başla" : 'Start NOX';
  String get authWelcome => isTurkish
      ? 'Bağlantılar bir yerden başlar.'
      : 'Every connection starts somewhere.';
  String get login => isTurkish ? 'Giriş Yap' : 'Sign in';
  String get register => isTurkish ? 'Kayıt Ol' : 'Create account';
  String get email => isTurkish ? 'E-posta' : 'Email';
  String get password => isTurkish ? 'Şifre' : 'Password';
  String get confirmPassword => isTurkish ? 'Şifre Tekrar' : 'Confirm password';
  String get forgotPassword =>
      isTurkish ? 'Şifremi Unuttum' : 'Forgot password';
  String get resetPassword => isTurkish
      ? 'Şifre Sıfırlama Bağlantısı Gönder'
      : 'Send password reset link';
  String get resetSent => isTurkish
      ? 'Eğer bu e-posta ile bir hesap varsa, sıfırlama bağlantısı gönderildi.'
      : 'If an account exists for this email, a reset link has been sent.';
  String get noAccount =>
      isTurkish ? 'Hesabın yok mu?' : "Don't have an account?";
  String get haveAccount =>
      isTurkish ? 'Zaten hesabın var mı?' : 'Already have an account?';
  String get ageRequirement => isTurkish
      ? 'NOX yalnızca 18 yaş ve üzeri kullanıcılar içindir.'
      : 'NOX is for people aged 18 and over.';
  String get passwordRequirements => isTurkish
      ? 'En az 8 karakter; büyük harf, küçük harf ve rakam içermeli.'
      : 'Use at least 8 characters with an uppercase letter, lowercase letter, and number.';
  String get securityMessage => isTurkish
      ? 'Güvenliğin ve gizliliğin bizim için önemli.'
      : 'Your safety and privacy matter to us.';
  String get privacy => isTurkish ? 'Gizlilik' : 'Privacy';
  String get terms => isTurkish ? 'Koşullar' : 'Terms';
  String get privacyPolicyTitle =>
      isTurkish ? 'Gizlilik Politikası' : 'Privacy Policy';
  String get termsOfServiceTitle =>
      isTurkish ? 'Kullanım Koşulları' : 'Terms of Service';
  String get continueWithGoogle =>
      isTurkish ? 'Google ile devam et' : 'Continue with Google';
  String get continueWithApple =>
      isTurkish ? 'Apple ile devam et' : 'Continue with Apple';
  String get continueWithEmail =>
      isTurkish ? 'E-posta ile devam et' : 'Continue with email';
  String get legalAcceptance => isTurkish
      ? 'Devam ederek aşağıdaki metinleri kabul edersin.'
      : 'By continuing you accept the documents below.';
  String get or => isTurkish ? 'veya' : 'or';
  String get verificationTitle =>
      isTurkish ? 'E-postanı doğrula' : 'Verify your email';
  String verificationBody(String? email) => isTurkish
      ? '${email ?? 'E-posta adresine'} bir doğrulama bağlantısı gönderdik. Spam klasörünü de kontrol etmeyi unutma.'
      : 'We sent a verification link to ${email ?? 'your email address'}. Please check your spam folder too.';
  String get resendVerification => isTurkish
      ? 'Doğrulama E-postasını Tekrar Gönder'
      : 'Resend verification email';
  String get checkVerification =>
      isTurkish ? 'Kontrol Et' : 'Check verification';
  String get logout => isTurkish ? 'Çıkış Yap' : 'Sign out';
  String get loading => isTurkish ? 'Lütfen bekle…' : 'Please wait…';
  String get profileSetupTitle =>
      isTurkish ? 'Profil kurulumu' : 'Profile setup';
  String get requiredField =>
      isTurkish ? 'Bu alan zorunludur.' : 'This field is required.';
  String get invalidEmail => isTurkish
      ? 'Geçerli bir e-posta adresi gir.'
      : 'Enter a valid email address.';
  String get passwordsDoNotMatch =>
      isTurkish ? 'Şifreler eşleşmiyor.' : 'Passwords do not match.';
  String get passwordNotStrong => isTurkish
      ? 'Şifre gereksinimleri karşılamıyor.'
      : 'Your password does not meet the requirements.';
  String authError(String? code) => switch (code) {
        'invalidCredentials' => isTurkish
            ? 'E-posta veya şifre hatalı. Bilgilerini kontrol edip tekrar deneyebilirsin.'
            : 'The email or password is incorrect. Please check and try again.',
        'emailAlreadyInUse' => isTurkish
            ? 'Bu e-posta ile zaten bir hesap var.'
            : 'An account already exists with this email.',
        'weakPassword' => passwordNotStrong,
        'invalidEmail' => invalidEmail,
        'tooManyRequests' => isTurkish
            ? 'Çok fazla deneme yapıldı. Lütfen biraz sonra tekrar dene.'
            : 'Too many attempts. Please try again later.',
        'networkError' => isTurkish
            ? 'Bağlantını kontrol edip tekrar dene.'
            : 'Check your connection and try again.',
        'userDisabled' => isTurkish
            ? 'Bu hesap devre dışı bırakılmış.'
            : 'This account has been disabled.',
        'signInCancelled' =>
          isTurkish ? 'Giriş işlemi iptal edildi.' : 'Sign-in was cancelled.',
        _ => isTurkish
            ? 'Bir sorun oluştu. Lütfen tekrar dene.'
            : 'Something went wrong. Please try again.',
      };

  String get profileDiscoveryEyebrow =>
      isTurkish ? 'KİŞİLİĞİNİ KEŞFET' : 'DISCOVER YOUR VIBE';
  String get profileDiscoveryTitle => isTurkish
      ? 'Seni sen yapan küçük detaylar.'
      : 'The small details that make you, you.';
  String get profileDiscoveryBody => isTurkish
      ? 'Yanıtların profilini tamamlamak için yalnızca cihazında saklanır.'
      : 'Your answers stay on this device while you build your profile.';
  String selectionHint(int minimum, int maximum) => isTurkish
      ? 'En az $minimum, en fazla $maximum seçim yap.'
      : 'Choose at least $minimum and up to $maximum.';
  String selectedCount(int count, int maximum) =>
      isTurkish ? '$count / $maximum seçildi' : '$count / $maximum selected';
  String get profileContinue => isTurkish ? 'Devam et' : 'Continue';
  String get profileSkip => isTurkish ? 'Şimdilik geç' : 'Skip for now';
  String get profileBack => isTurkish ? 'Geri' : 'Back';
  String get profilePersonalTitle => isTurkish
      ? 'Birini sana yaklaştıracak bir cümle yaz.'
      : 'Write one line that brings someone closer to you.';
  String get profilePersonalBody => isTurkish
      ? 'Keşfet’te kartın bu cümle olacak ve herkes okuyacak. Adını ya da iletişim bilgini yazma.'
      : 'This line is your card in discovery and everyone can read it. Leave out your name and contact details.';
  String get avatarLabel => isTurkish ? 'Avatarını seç' : 'Pick your avatar';
  String get avatarHelp => isTurkish
      ? 'Fotoğrafların açılana kadar seni o temsil eder.'
      : 'It stands in for you until your photos open.';
  String avatarName(String id) => switch (id) {
        'womanBun' => isTurkish ? 'Topuzlu kadın' : 'Woman with a bun',
        'womanLong' =>
          isTurkish ? 'Uzun siyah saçlı kadın' : 'Woman with long black hair',
        'womanBob' =>
          isTurkish ? 'Kısa kızıl saçlı kadın' : 'Woman with a red bob',
        'womanCurls' =>
          isTurkish ? 'Kıvırcık saçlı kadın' : 'Woman with curly hair',
        'womanPonytail' =>
          isTurkish ? 'At kuyruklu kadın' : 'Woman with a ponytail',
        'womanFringe' => isTurkish ? 'Kâküllü kadın' : 'Woman with a fringe',
        'womanWaves' =>
          isTurkish ? 'Dalgalı sarı saçlı kadın' : 'Woman with wavy blond hair',
        'womanScarf' =>
          isTurkish ? 'Başörtülü kadın' : 'Woman with a headscarf',
        'manQuiff' => isTurkish ? 'Kabarık saçlı erkek' : 'Man with a quiff',
        'manBeard' =>
          isTurkish ? 'Kızıl sakallı erkek' : 'Man with a red beard',
        'manShort' => isTurkish ? 'Kısa saçlı erkek' : 'Man with short hair',
        'manCurls' =>
          isTurkish ? 'Kıvırcık saçlı erkek' : 'Man with curly hair',
        'manGlasses' => isTurkish ? 'Gözlüklü erkek' : 'Man with glasses',
        'manCap' => isTurkish ? 'Bereli erkek' : 'Man with a beanie',
        'manLong' => isTurkish ? 'Uzun saçlı erkek' : 'Man with long hair',
        _ => isTurkish ? 'Bıyıklı erkek' : 'Man with a moustache',
      };
  String get sentenceLabel => isTurkish ? 'Sözün' : 'Your words';
  String get sentenceHelp => isTurkish
      ? 'Kartında herkes bunu okur. Kısa söz büyük görünür.'
      : 'Everyone reads this on your card. Short words look big.';
  String get sentenceContact => isTurkish
      ? 'Telefon, link ya da kullanıcı adı yazılamaz.'
      : 'Phone numbers, links and usernames are not allowed.';
  String get sentenceMissing =>
      isTurkish ? 'Henüz sözün yok.' : 'You have not written it yet.';
  String get privateAnswerLabel => isTurkish
      ? 'Kişisel yanıtın (profilin açılınca görünür)'
      : 'Your personal answer (shown after the reveal)';
  String get profilePersonalHint => isTurkish
      ? 'Örneğin: En iyi sohbetler plansız başlayanlardır.'
      : 'For example: The best conversations are the unplanned ones.';
  String charactersRemaining(int count) =>
      isTurkish ? '$count karakter kaldı' : '$count characters remaining';
  String get profileSummaryEyebrow =>
      isTurkish ? 'PROFİL ÖZETİ' : 'PROFILE SUMMARY';
  String get profileSummaryTitle => isTurkish
      ? 'Bağlantın düşüncelerinle başlasın.'
      : 'Let your connection start with your thoughts.';
  String get profileSummaryBody => isTurkish
      ? 'Bu yanıtları daha sonra profilinde düzenleyebilirsin.'
      : 'You can refine these answers in your profile later.';
  String get profileFinish =>
      isTurkish ? 'Profili tamamla' : 'Complete profile';
  String get profileSaved => isTurkish
      ? 'Taslağın bu cihazda kaydedildi.'
      : 'Your draft is saved on this device.';
  String profileQuestion(String key) =>
      _profileQuestionLabels[key]?[isTurkish ? 0 : 1] ?? key;
  String profileOption(String id) =>
      _profileOptionLabels[id]?[isTurkish ? 0 : 1] ?? id;

  static const _profileQuestionLabels = <String, List<String>>{
    'personality': [
      'Seni en iyi hangi özellikler anlatır?',
      'Which qualities describe you best?'
    ],
    'freeEvening': [
      'Boş bir akşamın nasıl geçer?',
      'How do you spend a free evening?'
    ],
    'attraction': [
      'Bir insanda seni ne etkiler?',
      'What draws you to someone?'
    ],
    'firstDate': [
      'İlk buluşma fikrin nedir?',
      'What sounds like a great first date?'
    ],
    'conversation': [
      'Sohbette neyi seversin?',
      'What do you enjoy in a conversation?'
    ],
    'lifeGoals': [
      'Hayatta seni ne ileri taşır?',
      'What moves you forward in life?'
    ],
    'weekend': ['İdeal hafta sonun?', 'Your ideal weekend?'],
    'music': ['Müzik dünyanda ne var?', 'What is in your music world?'],
    'travel': ['Seyahat tarzın?', 'Your travel style?'],
    'connection': [
      'Gerçek bir bağ senin için nedir?',
      'What makes a real connection for you?'
    ],
  };

  static const _profileOptionLabels = <String, List<String>>{
    'curious': ['Meraklı', 'Curious'],
    'funny': ['Komik', 'Funny'],
    'smart': ['Zeki', 'Smart'],
    'calm': ['Sakin', 'Calm'],
    'passionate': ['Tutkulu', 'Passionate'],
    'mysterious': ['Gizemli', 'Mysterious'],
    'creative': ['Yaratıcı', 'Creative'],
    'kind': ['Nazik', 'Kind'],
    'adventurous': ['Maceracı', 'Adventurous'],
    'ambitious': ['Hırslı', 'Ambitious'],
    'romantic': ['Romantik', 'Romantic'],
    'playful': ['Oyuncu ruhlu', 'Playful'],
    'thoughtful': ['Düşünceli', 'Thoughtful'],
    'social': ['Sosyal', 'Social'],
    'independent': ['Bağımsız', 'Independent'],
    'optimistic': ['İyimser', 'Optimistic'],
    'spontaneous': ['Spontane', 'Spontaneous'],
    'loyal': ['Sadık', 'Loyal'],
    'gentle': ['Yumuşak kalpli', 'Gentle'],
    'bold': ['Cesur', 'Bold'],
    'book': ['Kitap', 'Reading'],
    'series': ['Dizi', 'Series'],
    'friends': ['Arkadaşlar', 'Friends'],
    'music': ['Müzik', 'Music'],
    'walk': ['Gece yürüyüşü', 'A night walk'],
    'game': ['Oyun', 'Gaming'],
    'humor': ['Mizah', 'Humor'],
    'intelligence': ['Zekâ', 'Intelligence'],
    'kindness': ['İyilik', 'Kindness'],
    'confidence': ['Özgüven', 'Confidence'],
    'curiosity': ['Merak', 'Curiosity'],
    'ambition': ['Hırs', 'Ambition'],
    'calmEnergy': ['Sakin enerji', 'Calm energy'],
    'honesty': ['Dürüstlük', 'Honesty'],
    'coffee': ['Kahve', 'Coffee'],
    'museum': ['Müze', 'Museum'],
    'walkDate': ['Yürüyüş', 'A walk'],
    'dinner': ['Akşam yemeği', 'Dinner'],
    'concert': ['Konser', 'Concert'],
    'activity': ['Bir aktivite', 'An activity'],
    'deepTalk': ['Derin sohbet', 'Deep talk'],
    'banter': ['Tatlı atışma', 'Playful banter'],
    'ideas': ['Fikirler', 'Ideas'],
    'stories': ['Hikâyeler', 'Stories'],
    'listening': ['Dinlemek', 'Listening'],
    'questions': ['İyi sorular', 'Good questions'],
    'growth': ['Gelişim', 'Growth'],
    'career': ['Kariyer', 'Career'],
    'family': ['Aile', 'Family'],
    'travelGoal': ['Dünyayı görmek', 'Seeing the world'],
    'impact': ['Etki yaratmak', 'Making an impact'],
    'balance': ['Denge', 'Balance'],
    'slowMorning': ['Yavaş bir sabah', 'A slow morning'],
    'outdoors': ['Dışarıda olmak', 'Being outdoors'],
    'city': ['Şehirde kaybolmak', 'City wandering'],
    'hosting': ['Sofra kurmak', 'Hosting friends'],
    'exploring': ['Yeni yerler', 'Exploring'],
    'resting': ['Dinlenmek', 'Resting'],
    'indie': ['Indie', 'Indie'],
    'pop': ['Pop', 'Pop'],
    'electronic': ['Elektronik', 'Electronic'],
    'hiphop': ['Hip-hop', 'Hip-hop'],
    'jazz': ['Caz', 'Jazz'],
    'mixed': ['Her şeyden biraz', 'A bit of everything'],
    'beach': ['Sahil', 'Beach'],
    'cityBreak': ['Şehir kaçamağı', 'City break'],
    'nature': ['Doğa', 'Nature'],
    'roadTrip': ['Yolculuk', 'Road trip'],
    'culture': ['Kültür', 'Culture'],
    'staycation': ['Evde keşif', 'Staycation'],
    'trust': ['Güven', 'Trust'],
    'chemistry': ['Kimya', 'Chemistry'],
    'sharedValues': ['Ortak değerler', 'Shared values'],
    'growthTogether': ['Birlikte gelişmek', 'Growing together'],
    'funTogether': ['Birlikte gülmek', 'Having fun together'],
    'emotionalSafety': ['Duygusal güven', 'Emotional safety'],
    'patient': ['Sabırlı', 'Patient'],
    'honest': ['Açık sözlü', 'Outspoken'],
    'emotional': ['Duygusal', 'Emotional'],
    'energetic': ['Enerjik', 'Energetic'],
    'organized': ['Düzenli', 'Organized'],
    'dreamer': ['Hayalperest', 'Dreamer'],
    'shy': ['Utangaç', 'Shy'],
    'stubborn': ['İnatçı', 'Stubborn'],
    'homebody': ['Evcimen', 'Homebody'],
    'nightOwl': ['Gece kuşu', 'Night owl'],
    'earlyBird': ['Sabah insanı', 'Early bird'],
    'realistic': ['Gerçekçi', 'Realistic'],
    'film': ['Film', 'Movies'],
    'cooking': ['Yemek yapmak', 'Cooking'],
    'sport': ['Spor', 'Working out'],
    'drawing': ['Çizim ya da el işi', 'Drawing or crafts'],
    'instrument': ['Enstrüman çalmak', 'Playing an instrument'],
    'writing': ['Yazmak', 'Writing'],
    'podcast': ['Podcast', 'Podcasts'],
    'cafe': ['Kafede oturmak', 'Sitting in a café'],
    'petTime': ['Evcil hayvanımla', 'Time with my pet'],
    'familyTime': ['Ailemle', 'With my family'],
    'learning': ['Yeni bir şey öğrenmek', 'Learning something new'],
    'nothing': ['Hiçbir şey yapmamak', 'Doing nothing'],
    'voice': ['Ses tonu', 'Voice'],
    'smile': ['Gülüş', 'Smile'],
    'eyes': ['Bakış', 'The look in their eyes'],
    'manners': ['Nezaket', 'Good manners'],
    'goodListener': ['İyi dinlemesi', 'Being a good listener'],
    'passionForLife': ['Bir tutkusu olması', 'Having a passion'],
    'courage': ['Cesaret', 'Courage'],
    'emotionalDepth': ['Duygusal derinlik', 'Emotional depth'],
    'independence': ['Bağımsızlık', 'Independence'],
    'playfulness': ['Oyunbazlık', 'Playfulness'],
    'reliability': ['Güvenilirlik', 'Reliability'],
    'taste': ['Zevk ve tarz', 'Taste and style'],
    'seaside': ['Sahilde oturmak', 'Sitting by the sea'],
    'picnic': ['Piknik', 'A picnic'],
    'cinema': ['Sinema', 'Cinema'],
    'theatre': ['Tiyatro', 'Theatre'],
    'breakfast': ['Uzun bir kahvaltı', 'A long breakfast'],
    'bookshop': ['Kitapçı gezmek', 'Browsing a bookshop'],
    'streetFood': ['Sokak lezzetleri', 'Street food'],
    'gameNight': ['Kutu oyunu', 'Board games'],
    'hikeDate': ['Doğa yürüyüşü', 'A hike'],
    'cookTogether': ['Birlikte yemek yapmak', 'Cooking together'],
    'bikeRide': ['Bisiklet turu', 'A bike ride'],
    'dessert': ['Tatlıcı', 'Going for dessert'],
    'voiceNotes': ['Sesli mesajlar', 'Voice notes'],
    'longMessages': ['Uzun mesajlar', 'Long messages'],
    'memes': ['Komik paylaşımlar', 'Memes'],
    'dailyLife': ['Günlük hâller', 'Everyday life'],
    'childhood': ['Çocukluk anıları', 'Childhood memories'],
    'dreams': ['Hayaller', 'Dreams'],
    'filmsAndBooks': ['Film ve kitaplar', 'Films and books'],
    'philosophy': ['Felsefe', 'Philosophy'],
    'honestTalk': ['Lafı dolandırmamak', 'Getting to the point'],
    'lateNight': ['Gece konuşmaları', 'Late-night talks'],
    'silence': ['Rahat sessizlikler', 'Comfortable silence'],
    'debate': ['Tatlı tartışmalar', 'Friendly debate'],
    'freedom': ['Özgürlük', 'Freedom'],
    'love': ['Aşk', 'Love'],
    'peace': ['Huzur', 'Peace of mind'],
    'health': ['Sağlık', 'Health'],
    'creating': ['Bir şeyler üretmek', 'Creating things'],
    'ownBusiness': ['Kendi işimi kurmak', 'Starting my own business'],
    'financial': ['Maddi rahatlık', 'Financial comfort'],
    'helping': ['Birilerine dokunmak', 'Helping others'],
    'knowledge': ['Öğrenmek', 'Knowledge'],
    'friendship': ['Dostluklar', 'Friendships'],
    'livingAbroad': ['Başka bir ülkede yaşamak', 'Living abroad'],
    'simpleLife': ['Sade bir hayat', 'A simple life'],
    'longBreakfast': ['Uzun kahvaltı', 'A long breakfast'],
    'sleepIn': ['Öğlene kadar uyumak', 'Sleeping till noon'],
    'partying': ['Dans etmek', 'Going dancing'],
    'hobbies': ['Hobilerim', 'My hobbies'],
    'sportWeekend': ['Spor yapmak', 'Playing sports'],
    'familyVisit': ['Aile ziyareti', 'Visiting family'],
    'market': ['Pazar gezmek', 'Going to the market'],
    'exhibition': ['Sergi ve etkinlik', 'Exhibitions and events'],
    'marathon': ['Dizi maratonu', 'A series marathon'],
    'shortTrip': ['Kısa bir kaçamak', 'A short trip'],
    'gardening': ['Bitkilerle uğraşmak', 'Gardening'],
    'volunteering': ['Gönüllülük', 'Volunteering'],
    'rock': ['Rock', 'Rock'],
    'turkishPop': ['Türkçe pop', 'Turkish pop'],
    'anatolianRock': ['Anadolu rock', 'Anatolian rock'],
    'arabesk': ['Arabesk', 'Arabesque'],
    'folk': ['Halk müziği', 'Turkish folk'],
    'artMusic': ['Sanat müziği', 'Turkish classical'],
    'classical': ['Klasik müzik', 'Classical'],
    'metal': ['Metal', 'Metal'],
    'rnb': ['R&B ve soul', 'R&B and soul'],
    'soundtrack': ['Film müzikleri', 'Soundtracks'],
    'nineties': ['90’lar', 'The 90s'],
    'latin': ['Latin', 'Latin'],
    'camping': ['Kamp', 'Camping'],
    'backpack': ['Sırt çantasıyla', 'Backpacking'],
    'foodTrip': ['Yemek peşinde', 'For the food'],
    'winter': ['Kar ve kayak', 'Snow and skiing'],
    'islands': ['Adalar', 'Islands'],
    'historic': ['Tarihi yerler', 'Historic places'],
    'lastMinute': ['Son dakika kararı', 'Last-minute plans'],
    'planner': ['Planlı ve listeli', 'Planned with a list'],
    'soloTrip': ['Tek başıma', 'On my own'],
    'groupTrip': ['Kalabalık grupla', 'With a big group'],
    'farAway': ['Uzak ülkeler', 'Faraway countries'],
    'festivalTrip': ['Festival peşinde', 'For festivals'],
    'respect': ['Saygı', 'Respect'],
    'openness': ['Açık iletişim', 'Open communication'],
    'loyalty': ['Sadakat', 'Loyalty'],
    'space': ['Birbirine alan tanımak', 'Giving each other space'],
    'sharedHumor': ['Aynı şeylere gülmek', 'Laughing at the same things'],
    'support': ['Zor günde yanında olmak', 'Being there on hard days'],
    'tenderness': ['Şefkat', 'Tenderness'],
    'curiosityForEach': [
      'Birbirini merak etmek',
      'Staying curious about each other'
    ],
    'sharedDreams': ['Ortak hayaller', 'Shared dreams'],
    'smallThings': ['Küçük şeyler', 'The little things'],
    'beingYourself': ['Kendin olabilmek', 'Being yourself'],
    'comfortableSilence': ['Birlikte susabilmek', 'Being quiet together'],
  };

  String get profileSaving =>
      isTurkish ? 'Profilin hazırlanıyor...' : 'Preparing your profile...';
  String get profileCompleted =>
      isTurkish ? 'Profil tamamlandı.' : 'Profile completed.';
  String get profileSaveFailed => isTurkish
      ? 'Profilin kaydedilemedi. İnternet bağlantını kontrol edip tekrar deneyebilirsin.'
      : 'Your profile could not be saved. Check your internet connection and try again.';
  String get profileRetry => isTurkish ? 'Tekrar dene' : 'Try again';
  String get profileGenericError =>
      isTurkish ? 'Bir hata oluştu.' : 'Something went wrong.';

  String get discoveryTitle =>
      isTurkish ? 'Bugün kimle tanışacaksın?' : 'Meet someone new.';
  String get matchesTitle => isTurkish ? 'Eşleşmeler' : 'Matches';
  String get matchesLoading =>
      isTurkish ? 'Eşleşmeler yükleniyor.' : 'Loading matches.';
  String get matchesEmptyTitle =>
      isTurkish ? 'Henüz bir eşleşmen yok.' : 'You do not have a match yet.';
  String get matchesEmptyBody => isTurkish
      ? 'Doğru kişiyle karşılaşmak için keşfetmeye devam et.'
      : 'Keep discovering to meet the right person.';
  String get matchesContinueDiscovering =>
      isTurkish ? 'Keşfetmeye Devam Et' : 'Keep discovering';
  String get matchesUnavailable => isTurkish
      ? 'Eşleşmeler şu anda yüklenemiyor.'
      : 'Matches cannot be loaded right now.';
  String get matchesRetry => isTurkish ? 'Tekrar Dene' : 'Try again';
  String get matchEnd => isTurkish ? 'Eşleşmeyi bitir' : 'End match';
  String get matchEndTitle =>
      isTurkish ? 'Eşleşmeyi bitirmek istiyor musun?' : 'End this match?';
  String get matchEndBody => isTurkish
      ? 'Sohbet ikiniz için de kapanır ve geri alınamaz. Karşı tarafa kimin bitirdiği söylenmez.'
      : 'The chat closes for both of you and this cannot be undone. The other person is not told who ended it.';
  String get matchEnded => isTurkish ? 'Eşleşme bitti.' : 'Match ended.';

  /// Asked by a member's character about the member.
  String guessQuestion(String key) => switch (key) {
        'personality' =>
          isTurkish ? 'Beni hangisi anlatır?' : 'Which one is me?',
        'freeEvening' => isTurkish
            ? 'Boş akşamımda ne yaparım?'
            : 'What do I do on a free evening?',
        'firstDate' => isTurkish
            ? 'İlk buluşmada ne isterim?'
            : 'What do I want on a first date?',
        'conversation' => isTurkish
            ? 'Sohbette neyi severim?'
            : 'What do I enjoy in a conversation?',
        'lifeGoals' => isTurkish
            ? 'Hayatta beni ne ileri taşır?'
            : 'What moves me forward in life?',
        'music' => isTurkish ? 'Ne dinlerim?' : 'What do I listen to?',
        'travel' => isTurkish ? 'Nasıl gezerim?' : 'How do I travel?',
        _ => isTurkish
            ? 'Gerçek bağ benim için nedir?'
            : 'What makes a real connection for me?',
      };
  String _topic(String key) => switch (key) {
        'personality' => isTurkish ? 'Kişilik' : 'Personality',
        'freeEvening' => isTurkish ? 'Boş akşam' : 'Free evening',
        'firstDate' => isTurkish ? 'İlk buluşma' : 'First date',
        'conversation' => isTurkish ? 'Sohbet' : 'Conversation',
        'lifeGoals' => isTurkish ? 'Hayat' : 'Life',
        'music' => isTurkish ? 'Müzik' : 'Music',
        'travel' => isTurkish ? 'Seyahat' : 'Travel',
        _ => isTurkish ? 'Gerçek bağ' : 'Real connection',
      };
  String get guessRight =>
      isTurkish ? 'Beni tanıyor gibisin!' : 'You seem to know me!';
  String get guessWrong => isTurkish ? 'Şaşırttım mı?' : 'Surprised?';
  String get guessHint =>
      isTurkish ? 'Bil, yüzümü gör.' : 'Guess and see my face.';
  String get guessAgain => isTurkish
      ? 'Bu değildi. Bir hakkın daha var.'
      : 'Not that one. One more try.';
  String get guessFirst => isTurkish ? 'İlk tahminde bildin!' : 'First try!';
  String get guessSecond => isTurkish ? 'İkincide bildin!' : 'Second try!';
  String get guessFailed => isTurkish
      ? 'Tahminin gönderilemedi. Tekrar dene.'
      : 'Your guess was not sent. Try again.';
  String get guessedYouFirst =>
      isTurkish ? 'Seni ilk tahminde bildi' : 'Guessed you on the first try';
  String get photoShow => isTurkish ? 'Fotoğrafı Gör' : 'See the photo';
  String photoState(String clarity) => switch (clarity) {
        'frosted' => isTurkish ? 'Buzlu fotoğraf' : 'Frosted photo',
        'half' => isTurkish ? 'Yarısı açılmış fotoğraf' : 'Half-cleared photo',
        _ => isTurkish ? 'Fotoğraf' : 'Photo',
      };
  String get photoChoiceTitle =>
      isTurkish ? 'Fotoğrafın Keşfet’te' : 'Your photo in Discover';
  String get photoChoiceBody => isTurkish
      ? 'İlk fotoğrafın buzlu başlar, seninle ilgili bir soruya tahminde bulunana açılır. Diğer fotoğrafların ikiniz de onaylayana kadar gizli kalır. Bunu profilinden değiştirebilirsin.'
      : 'Your first photo starts frosted and opens for those who guess an answer about you. Your other photos stay hidden until you both agree. You can change this in your profile.';
  String photoChoice(String id) => id == 'show'
      ? (isTurkish ? 'Tahmin edene görünsün' : 'Show it to those who guess')
      : (isTurkish ? 'Gizli kalsın' : 'Keep it hidden');
  String get photoSectionBody => isTurkish
      ? 'İkiniz de onaylayana kadar gizli kalırlar.'
      : 'They stay hidden until you both agree.';
  String photoCheckLabel(String check) => switch (check) {
        'rejected' => isTurkish ? 'Uygun değil' : 'Not allowed',
        'review' => isTurkish ? 'İnceleniyor' : 'In review',
        'noFace' => isTurkish ? 'Yüz görünmüyor' : 'No face',
        _ => isTurkish ? 'Bekliyor' : 'Waiting',
      };
  String photoCheckNote(String check) => switch (check) {
        'rejected' => isTurkish
            ? 'Uygun olmayan fotoğraf kimseye gösterilmez. Silip başkasını ekleyebilirsin.'
            : 'A photo that is not allowed is shown to nobody. You can delete it and add another.',
        'review' => isTurkish
            ? 'İncelenen fotoğraf, onaylanana kadar kimseye gösterilmez.'
            : 'A photo in review is shown to nobody until it is approved.',
        'noFace' => isTurkish
            ? 'İlk fotoğrafında yüz seçilemedi. Keşfet’te avatarın görünür.'
            : 'We could not find a face in your first photo. Discover shows your avatar.',
        _ => isTurkish
            ? 'Bekleyen fotoğraf henüz denetlenemedi. Profilini yeniden açtığında tekrar denenir.'
            : 'A waiting photo could not be checked yet. We try again when you reopen your profile.',
      };
  String get verifiedLabel =>
      isTurkish ? 'Doğrulanmış profil' : 'Verified profile';
  String get verifiedMeaning => isTurkish
      ? 'Fotoğrafı özçekimle doğrulandı'
      : 'Photo verified with a selfie';
  String get verifyTitle =>
      isTurkish ? 'Profilini doğrula' : 'Verify your profile';
  String get verifyPrivacy => isTurkish
      ? 'Özçekimini yalnızca ekibimizden biri görür. Karar verilince silinir.'
      : 'Only someone on our team sees your selfie. It is deleted once a decision is made.';
  String get verifyStart => isTurkish ? 'Başla' : 'Start';
  String get verifyPreparing => isTurkish ? 'Hazırlanıyor…' : 'Getting ready…';
  String get verifyPoseBody => isTurkish
      ? 'Yüzün ve elin birlikte görünsün. Fotoğrafı 15 dakika içinde göndermelisin.'
      : 'Keep your face and hand in the picture. Send it within 15 minutes.';
  String get verifyShoot => isTurkish ? 'Özçekim yap' : 'Take a selfie';
  String get verifySelfie => isTurkish ? 'Özçekim' : 'Selfie';
  String get verifyLook =>
      isTurkish ? 'Böyle iyi mi?' : 'Does this look right?';
  String get verifySend => isTurkish ? 'Gönder' : 'Send';
  String get verifySending => isTurkish ? 'Gönderiliyor…' : 'Sending…';
  String get verifyRetake => isTurkish ? 'Yeniden çek' : 'Take another';
  String get selfieReviewTitle =>
      isTurkish ? 'Profil doğrulama' : 'Profile verification';
  String get selfieProfile => isTurkish ? 'Profil fotoğrafı' : 'Profile photo';
  String get selfieNoPhotos => isTurkish
      ? 'Karşılaştırılacak onaylı fotoğraf yok.'
      : 'There is no approved photo to compare.';
  String get selfieQuestion => isTurkish
      ? 'Hareket doğru mu ve her fotoğrafta özçekimdeki kişi var mı?'
      : 'Is the pose right, and is the person in the selfie in every photo?';
  String get selfieApproveTitle =>
      isTurkish ? 'İşaret verilsin mi?' : 'Give the mark?';
  String get selfieApproveBody => isTurkish
      ? 'Bu üyenin adının yanında doğrulama işareti görünür. Özçekim silinir, bu yüzden karar geri alınamaz.'
      : 'The verified mark appears next to this member’s name. The selfie is deleted, so this cannot be undone.';
  String get selfieGive => isTurkish ? 'İşareti ver' : 'Give the mark';
  String get selfieRejectTitle =>
      isTurkish ? 'Neden reddediyorsun?' : 'Why are you turning it down?';
  String get selfieApproved =>
      isTurkish ? 'İşaret verildi.' : 'The mark was given.';
  String get selfieRejected =>
      isTurkish ? 'Doğrulama reddedildi.' : 'Verification turned down.';
  String get selfieEmptyTitle =>
      isTurkish ? 'Bekleyen doğrulama yok' : 'No verifications are waiting';
  String get selfieEmptyBody => isTurkish
      ? 'Profilini doğrulamak isteyen üyelerin özçekimleri burada sıraya girer.'
      : 'Selfies from members who want to verify their profile line up here.';
  String verifyPose(int fingers, String place) {
    final where = switch (place) {
      'cheek' => isTurkish ? 'yanağının yanında' : 'next to your cheek',
      'chin' => isTurkish ? 'çenenin altında' : 'under your chin',
      _ => isTurkish ? 'başının üstünde' : 'above your head',
    };
    return isTurkish
        ? 'Elini $where tut ve parmaklarınla $fingers göster.'
        : 'Hold your hand $where and show $fingers with your fingers.';
  }

  String verifyPill(String status) => switch (status) {
        'waiting' => isTurkish ? 'Doğrulama inceleniyor' : 'In review',
        'rejected' => isTurkish ? 'Tekrar doğrula' : 'Verify again',
        'changed' => isTurkish ? 'İşaretini yenile' : 'Renew your mark',
        _ => verifyTitle,
      };
  String verifyHeadline(String status) => switch (status) {
        'waiting' => isTurkish ? 'Özçekimin bizde' : 'We have your selfie',
        'verified' => isTurkish ? 'Doğrulandın' : 'You are verified',
        'rejected' => isTurkish ? 'Bu sefer olmadı' : 'Not this time',
        'changed' => isTurkish ? 'İşaretini yenile' : 'Renew your mark',
        _ => isTurkish ? 'Gerçek olduğunu göster' : 'Show that you are real',
      };
  String verifyBody(String status) => switch (status) {
        'waiting' => isTurkish
            ? 'Fotoğraflarınla karşılaştırıyoruz. Sonucu profilinde görürsün.'
            : 'We are comparing it with your photos. You will see the result in your profile.',
        'verified' => isTurkish
            ? 'İşaret, ilk fotoğrafının gerçekten sen olduğunu gösterir. İlk fotoğrafını değiştirirsen yeniden doğrulaman gerekir.'
            : 'The mark shows that your first photo is really you. If you change your first photo, you need to verify again.',
        'changed' => isTurkish
            ? 'İşaret ilk fotoğrafına bağlı ve o değişti. Yeni bir özçekimle geri alabilirsin.'
            : 'The mark belongs to your first photo, and that one changed. A new selfie brings it back.',
        _ => isTurkish
            ? 'Senden bir hareket isteyeceğiz. O hareketle özçekim yaparsın, biz de fotoğraflarınla karşılaştırırız. Uygun bulursak adının yanında bu işaret görünür.'
            : 'We ask for a pose, you take a selfie doing it, and we compare it with your photos. If they match, this mark appears next to your name.',
      };
  String verifyRejected(String reason) => switch (reason) {
        'different' => isTurkish
            ? 'Özçekimindeki kişiyi bütün profil fotoğraflarında göremedik. Sana ait olmayanları değiştirip tekrar deneyebilirsin.'
            : 'We could not find the person in your selfie in every profile photo. Replace the ones that are not of you and try again.',
        'pose' => isTurkish
            ? 'Özçekimin istenen hareketi göstermiyordu. Yeni bir hareketle tekrar deneyebilirsin.'
            : 'Your selfie did not show the pose we asked for. Try again with a new one.',
        _ => isTurkish
            ? 'Yüzün net görünmüyordu. Aydınlık bir yerde tekrar deneyebilirsin.'
            : 'Your face was not clear. Try again somewhere bright.',
      };
  String verifyError(String code) => switch (code) {
        'photo' => isTurkish
            ? 'Önce ilk sıraya yüzünün göründüğü, onaylanmış bir fotoğraf koymalısın.'
            : 'First you need an approved first photo that shows your face.',
        'face' => isTurkish
            ? 'Fotoğrafta tek ve net bir yüz bulamadık. Tekrar çek.'
            : 'We could not find one clear face. Take another picture.',
        'expired' => isTurkish
            ? 'Süre doldu. Yeniden başla, sana yeni bir hareket verelim.'
            : 'Time ran out. Start again for a new pose.',
        'limit' => isTurkish
            ? 'Bugün çok fazla denedin. Yarın tekrar deneyebilirsin.'
            : 'Too many tries today. You can try again tomorrow.',
        'camera' => isTurkish
            ? 'Kamera açılamadı. Telefon ayarlarından izin verip tekrar dene.'
            : 'The camera did not open. Allow it in your phone settings and try again.',
        'waiting' => isTurkish
            ? 'Bir özçekimin zaten inceleniyor.'
            : 'One of your selfies is already in review.',
        'verified' => isTurkish
            ? 'Profilin zaten doğrulanmış.'
            : 'You are already verified.',
        _ => isTurkish
            ? 'Olmadı. İnternetini kontrol edip tekrar dene.'
            : 'That did not work. Check your connection and try again.',
      };
  String selfieCount(int total) => isTurkish
      ? '$total doğrulama bekliyor'
      : total == 1
          ? '1 verification is waiting'
          : '$total verifications are waiting';
  String selfieExpected(String pose) =>
      isTurkish ? 'İstenen hareket: $pose' : 'The pose we asked for: $pose';
  String selfieReason(String reason) => switch (reason) {
        'different' => isTurkish ? 'Aynı kişi değil' : 'Not the same person',
        'pose' => isTurkish ? 'Hareket yanlış' : 'The pose is wrong',
        _ => isTurkish ? 'Yüz net değil' : 'The face is not clear',
      };
  String get reviewTitle => isTurkish ? 'Fotoğraf onayı' : 'Photo review';
  String get reviewApprove => isTurkish ? 'Onayla' : 'Approve';
  String get reviewReject => isTurkish ? 'Reddet' : 'Reject';
  String get reviewLater => isTurkish ? 'Sonraya bırak' : 'Leave for later';
  String get reviewApproved =>
      isTurkish ? 'Fotoğraf onaylandı.' : 'Photo approved.';
  String get reviewRejected =>
      isTurkish ? 'Fotoğraf reddedildi.' : 'Photo rejected.';
  String get reviewUndo => isTurkish ? 'Geri al' : 'Undo';
  String get reviewRetry => isTurkish ? 'Tekrar dene' : 'Try again';
  String get reviewRefresh => isTurkish ? 'Yenile' : 'Refresh';
  String get reviewEmptyTitle =>
      isTurkish ? 'Bekleyen fotoğraf yok' : 'No photos are waiting';
  String get reviewEmptyBody => isTurkish
      ? 'Emin olunamayan veya şikâyet edilen fotoğraflar burada sıraya girer.'
      : 'Photos that are doubtful or reported line up here.';
  String get reviewLoadFailed =>
      isTurkish ? 'Fotoğraflar yüklenemedi' : 'The photos could not be loaded';
  String get reviewDeniedTitle =>
      isTurkish ? 'Bu ekranı açamazsın' : 'You cannot open this screen';
  String get reviewDeniedBody => isTurkish
      ? 'Fotoğrafları yalnızca yönetici inceleyebilir.'
      : 'Only an administrator can review photos.';
  String get reviewPhotoFailed =>
      isTurkish ? 'Fotoğraf açılamadı.' : 'The photo could not be opened.';
  String get reviewNoName => isTurkish ? 'İsimsiz üye' : 'Unnamed member';
  String reviewCount(int total) => isTurkish
      ? '$total fotoğraf bekliyor'
      : total == 1
          ? '1 photo is waiting'
          : '$total photos are waiting';
  String reviewPhotoOf(String member) =>
      isTurkish ? 'İncelenen fotoğraf: $member' : 'Photo in review: $member';
  String reviewReason(String reason) => switch (reason) {
        'reported' => isTurkish ? 'Şikâyet edildi' : 'Reported by a member',
        'duplicate' => isTurkish
            ? 'Aynı fotoğraf başka bir hesapta da var'
            : 'The same photo is on another account',
        'seenBefore' => isTurkish
            ? 'Daha önce durdurulan bir fotoğrafa benziyor'
            : 'Looks like a photo that was held before',
        _ => isTurkish
            ? 'Çıplaklık içerebilir, emin olunamadı'
            : 'May contain nudity, the check was not sure',
      };
  String reviewError(String code) => switch (code) {
        'accessDenied' => reviewDeniedBody,
        'changed' => isTurkish
            ? 'Bu fotoğraf değişmiş ya da karara bağlanmış. Liste yenilendi.'
            : 'This photo changed or was already decided. The list is refreshed.',
        _ => isTurkish
            ? 'Kaydedilemedi. İnternetini kontrol edip tekrar dene.'
            : 'It was not saved. Check your connection and try again.',
      };
  String get reportsTitle => isTurkish ? 'Şikâyetler' : 'Reports';
  String get reportsWaiting => isTurkish ? 'Bekleyenler' : 'Waiting';
  String get reportsRestricted =>
      isTurkish ? 'Kısıtlı hesaplar' : 'Restricted accounts';
  String get reportsEmptyTitle =>
      isTurkish ? 'Bekleyen şikâyet yok' : 'No reports are waiting';
  String get reportsEmptyBody => isTurkish
      ? 'Üyelerin gönderdiği bildirimler burada sıraya girer.'
      : 'What members report lines up here.';
  String get restrictedEmpty =>
      isTurkish ? 'Kısıtlı hesap yok' : 'No account is restricted';
  String reportsCount(int total) => isTurkish
      ? '$total üye inceleme bekliyor'
      : total == 1
          ? '1 member is waiting for review'
          : '$total members are waiting for review';
  String get reportUrgent => isTurkish ? 'Öncelikli' : 'Urgent';
  String reportPeople(int people) => isTurkish
      ? '$people kişi şikâyet etti'
      : people == 1
          ? 'Reported by 1 person'
          : 'Reported by $people people';
  String memberTitle(String? name, int? age) =>
      [name ?? reviewNoName, if (age != null) '$age'].join(', ');
  String get reportLoadFailed =>
      isTurkish ? 'Şikâyetler yüklenemedi' : 'The reports could not be loaded';
  String get reportDenied => isTurkish
      ? 'Şikâyetleri yalnızca yönetici inceleyebilir.'
      : 'Only an administrator can review reports.';
  String get memberCaseTitle => isTurkish ? 'Üye' : 'Member';
  String get reportCaseDone => isTurkish
      ? 'Bu üye için bekleyen şikâyet kalmadı'
      : 'No report about this member is waiting';
  String get reportGone => isTurkish
      ? 'Bu hesap silinmiş. Yalnızca şikâyeti kapatabilirsin.'
      : 'This account was deleted. You can only close the report.';
  String reportCount(int shown, int waiting) => isTurkish
      ? waiting > shown
          ? 'Şikâyetler ($waiting, ilk $shown)'
          : 'Şikâyetler ($waiting)'
      : waiting > shown
          ? 'Reports ($waiting, first $shown)'
          : 'Reports ($waiting)';
  String reportTalk(String reporter) => isTurkish
      ? '$reporter ile son mesajları'
      : 'Latest messages with $reporter';
  String get reportNoTalk =>
      isTurkish ? 'Aralarında mesaj yok.' : 'They exchanged no messages.';
  String get reportHistory => isTurkish ? 'Önceki kararlar' : 'Past decisions';
  String get reportDismiss => isTurkish ? 'Sorun yok' : 'No problem';
  String get reportAct => isTurkish ? 'İşlem yap' : 'Take action';
  String get reportApply => isTurkish ? 'Kararı uygula' : 'Apply decision';
  String get reportTellReason =>
      isTurkish ? 'Üyeye gösterilecek neden' : 'Reason shown to the member';
  String _days(int days) => isTurkish
      ? '$days gün'
      : days == 1
          ? '1 day'
          : '$days days';
  String reportOption(ReportAction action, int? days) => switch (action) {
        ReportAction.dismiss => reportDismiss,
        ReportAction.warn => isTurkish ? 'Uyar' : 'Warn',
        ReportAction.suspend => isTurkish
            ? '${_days(days ?? 1)} askıya al'
            : 'Suspend for ${_days(days ?? 1)}',
        ReportAction.close => isTurkish ? 'Hesabı kapat' : 'Close the account',
      };
  String reportOptionBody(ReportAction action) => switch (action) {
        ReportAction.warn => isTurkish
            ? 'Uyarıyı okur, sonra devam eder.'
            : 'Reads the warning, then goes on.',
        ReportAction.close => isTurkish
            ? 'Süresiz. Kısıtlı hesaplardan geri açabilirsin.'
            : 'No end date. You can reopen it under restricted accounts.',
        _ => isTurkish
            ? 'Uygulamayı kullanamaz, kimse onu görmez.'
            : 'Cannot use the app and nobody sees them.',
      };
  String reportDone(ReportAction action) => switch (action) {
        ReportAction.dismiss =>
          isTurkish ? 'Şikâyet kapatıldı.' : 'The report is closed.',
        ReportAction.warn =>
          isTurkish ? 'Üye uyarıldı.' : 'The member was warned.',
        ReportAction.suspend =>
          isTurkish ? 'Hesap askıya alındı.' : 'The account is suspended.',
        ReportAction.close =>
          isTurkish ? 'Hesap kapatıldı.' : 'The account is closed.',
      };
  String reportPast(String action, int? days) => switch (action) {
        'warn' => isTurkish ? 'Uyarıldı' : 'Warned',
        'suspend' => isTurkish
            ? '${_days(days ?? 1)} askıya alındı'
            : 'Suspended for ${_days(days ?? 1)}',
        'close' => isTurkish ? 'Hesap kapatıldı' : 'Account closed',
        'photo' => isTurkish ? 'Fotoğraf kaldırıldı' : 'Photo removed',
        'texts' => isTurkish ? 'Yazıları silindi' : 'Texts cleared',
        'plan' => isTurkish ? 'Planı değiştirildi' : 'Plan changed',
        'extras' => isTurkish ? 'Hak verildi' : 'Extras given',
        'erase' => isTurkish ? 'Hesap silindi' : 'Account erased',
        'lift' => isTurkish ? 'Kısıtlama kaldırıldı' : 'Restriction lifted',
        _ => isTurkish ? 'Sorun bulunmadı' : 'No problem found',
      };
  String get reportLift =>
      isTurkish ? 'Kısıtlamayı kaldır' : 'Lift restriction';
  String get reportLiftTitle =>
      isTurkish ? 'Kısıtlama kaldırılsın mı?' : 'Lift the restriction?';
  String get reportLiftBody => isTurkish
      ? 'Üye uygulamayı hemen yeniden kullanabilir ve başkalarına görünür.'
      : 'The member can use the app again at once and becomes visible.';
  String get reportLifted =>
      isTurkish ? 'Kısıtlama kaldırıldı.' : 'The restriction is lifted.';
  String reportError(String code) => switch (code) {
        'accessDenied' => reportDenied,
        'administrator' => isTurkish
            ? 'Yönetici hesapları buradan kısıtlanamaz veya silinemez.'
            : 'Administrators cannot be restricted or erased here.',
        'restricted' => isTurkish
            ? 'Bu hesap zaten kısıtlı, uyarı gönderilemez.'
            : 'This account is already restricted and cannot be warned.',
        'changed' => isTurkish
            ? 'Bu kayıt az önce değişmiş. Liste yenilendi.'
            : 'This was changed a moment ago. The list is refreshed.',
        _ => isTurkish
            ? 'Kaydedilemedi. İnternetini kontrol edip tekrar dene.'
            : 'It was not saved. Check your connection and try again.',
      };
  String standingTitle(StandingStatus status) => switch (status) {
        StandingStatus.warned =>
          isTurkish ? 'Bir uyarın var' : 'You have a warning',
        StandingStatus.suspended =>
          isTurkish ? 'Hesabın askıya alındı' : 'Your account is suspended',
        StandingStatus.closed =>
          isTurkish ? 'Hesabın kapatıldı' : 'Your account is closed',
      };
  String get standingUnderageTitle => isTurkish
      ? 'NOX 18 yaş ve üzeri içindir'
      : 'NOX is for people aged 18 and over';
  String get standingUnderageBody => isTurkish
      ? 'Hesabın 18 yaşına gireceğin güne kadar kapalı kalır ve kimse seni göremez. Bir yanlışlık olduğunu düşünüyorsan uygulama mağazasındaki NOX sayfasında yer alan destek adresine yaz.'
      : 'Your account stays closed until the day you turn 18, and nobody can see you. If you think this is a mistake, write to the support address on the NOX page in the app store.';
  String get standingReason => isTurkish ? 'Neden' : 'Reason';
  String get standingUntil => isTurkish ? 'Açılacağı zaman' : 'Opens again';
  String standingBody(StandingStatus status) => status == StandingStatus.warned
      ? isTurkish
          ? 'Hakkında bir bildirim aldık ve inceledik. Kurallara uymayan davranış sürerse hesabın askıya alınabilir veya kapatılabilir.'
          : 'We received a report about you and reviewed it. If this goes on, your account may be suspended or closed.'
      : isTurkish
          ? 'Bu sürede NOX’u kullanamazsın ve kimse seni göremez. Yanlış olduğunu düşünüyorsan uygulama mağazasındaki NOX sayfasında yer alan destek adresine yaz.'
          : 'Meanwhile you cannot use NOX and nobody can see you. If you think this is wrong, write to the support address on the NOX page in the app store.';
  String get standingUnderstood => isTurkish ? 'Anladım' : 'I understand';
  String get standingDelete => isTurkish ? 'Hesabımı sil' : 'Delete my account';
  String standingShort(Standing standing) => switch (standing.status) {
        StandingStatus.suspended => isTurkish
            ? 'Askıda, açılacağı zaman: ${standing.until == null ? '-' : dateTime(standing.until!)}'
            : 'Suspended until ${standing.until == null ? '-' : dateTime(standing.until!)}',
        StandingStatus.closed => isTurkish ? 'Hesap kapalı' : 'Account closed',
        StandingStatus.warned => isTurkish ? 'Uyarıldı' : 'Warned',
      };
  String dateTime(DateTime at) {
    String two(int n) => '$n'.padLeft(2, '0');
    final t = at.toLocal();
    return '${two(t.day)}.${two(t.month)}.${t.year} ${two(t.hour)}:${two(t.minute)}';
  }

  String get pushTitle =>
      isTurkish ? 'Telefon Bildirimleri' : 'Phone Notifications';
  String get pushAskTitle =>
      isTurkish ? 'Söz gelince haberin olsun mu?' : 'Shall we tell you?';
  String get pushAskBody => isTurkish
      ? 'Bir cevap ya da eşleşme olunca telefonuna haber veririz. Bildirimde isim ve mesaj görünmez.'
      : 'We tell your phone about answers and matches. It never shows names or messages.';
  String get pushAskYes => isTurkish ? 'Haber ver' : 'Tell me';
  String get pushAskNo => isTurkish ? 'Şimdi değil' : 'Not now';
  String get pushClosed => isTurkish
      ? 'Bu telefonda NOX bildirimleri kapalı.'
      : 'NOX notifications are off on this phone.';
  String get pushAllow => isTurkish ? 'İzin ver' : 'Allow';
  String get pushBlocked => isTurkish
      ? 'İzin verilmedi. Telefonunun ayarlarından NOX bildirimlerini açabilirsin.'
      : 'Not allowed. You can turn NOX notifications on in your phone’s settings.';
  String get pushSaveFailed => isTurkish
      ? 'Kaydedilemedi. Tekrar deneyebilirsin.'
      : 'It was not saved. Please try again.';
  String get pushLoadFailed =>
      isTurkish ? 'Ayarlar yüklenemedi.' : 'The settings could not be loaded.';
  String get pushPrivacy => isTurkish
      ? 'Bildirimler yalnızca bir şey olduğunu söyler. İsimler ve mesajlar kilit ekranında görünmez.'
      : 'Notifications only say that something happened. Names and messages never appear on your lock screen.';
  String pushKind(PushKind kind) => switch (kind) {
        PushKind.messages => isTurkish ? 'Yeni mesaj' : 'New message',
        PushKind.turns => isTurkish ? 'Sıra sende' : 'Your turn',
        PushKind.matches => isTurkish ? 'Yeni eşleşme' : 'New match',
        PushKind.reveals => isTurkish ? 'Profil açıldı' : 'Profile opened',
      };
  String pushKindBody(PushKind kind) => switch (kind) {
        PushKind.messages => isTurkish
            ? 'Art arda gelen mesajlar tek bildirim olur.'
            : 'Messages in a row become one notification.',
        PushKind.turns => isTurkish
            ? 'Biri sohbet başlatınca ya da soruyu yanıtlayınca.'
            : 'When someone starts a chat or answers a question.',
        PushKind.matches => isTurkish
            ? 'İlginiz karşılıklı olunca.'
            : 'When the interest is mutual.',
        PushKind.reveals => isTurkish
            ? 'İkiniz de fotoğrafları açmayı seçince.'
            : 'When you both choose to open the photos.',
      };

  String get presenceTitle => isTurkish ? 'Görünürlük' : 'Visibility';
  String get presenceOpen =>
      isTurkish ? 'Herkese görün' : 'Visible to everyone';
  String get presenceAway => isTurkish ? 'Ara ver' : 'Take a break';
  String presenceName(PresenceMode mode) => switch (mode) {
        PresenceMode.open => presenceOpen,
        PresenceMode.incognito =>
          isTurkish ? 'Görünmez · Deluxe' : 'Incognito · Deluxe',
        PresenceMode.away => presenceAway,
      };
  String presenceBody(PresenceMode mode) => switch (mode) {
        PresenceMode.open => isTurkish
            ? 'Sana uyan herkes seni Keşfet’te görebilir.'
            : 'Everyone who suits you can find you in discovery.',
        PresenceMode.incognito => isTurkish
            ? 'Gezmeye devam edersin. Seni Keşfet’te yalnızca ilgi gösterdiğin kişiler görür.'
            : 'You keep browsing. Only the people you show interest in can find you.',
        PresenceMode.away => isTurkish
            ? 'Keşfet durur, telefonuna bildirim gelmez. Eşleşmelerin ve sohbetlerin sürer.'
            : 'Discovery and notifications stop. Your matches and chats stay.',
      };
  String get awayHowLong => isTurkish ? 'Ne kadar?' : 'For how long?';
  String awayDays(int? days) => switch (days) {
        1 => isTurkish ? '1 gün' : '1 day',
        7 => isTurkish ? '1 hafta' : '1 week',
        _ => isTurkish ? 'Ben dönene kadar' : 'Until I come back',
      };
  String get awayTitle => isTurkish ? 'Ara verdin' : 'You are on a break';
  String get awayBody => isTurkish
      ? 'Keşfet’te görünmüyorsun ve bildirim almıyorsun. Eşleştiğin kişiler ara verdiğini görür.'
      : 'You are not in discovery and get no notifications. Your matches can see that you are away.';
  String awayUntil(String time) => isTurkish ? 'Dönüş: $time.' : 'Back: $time.';
  String get awayOpenEnd => isTurkish
      ? 'Sen dönene kadar ara sürer.'
      : 'Your break lasts until you come back.';
  String get awayBack => isTurkish ? 'Geri dön' : 'Come back';
  String get awayInstead =>
      isTurkish ? 'Silmek yerine ara ver' : 'Take a break instead';
  String awayMatch(String name) => isTurkish
      ? '${name.isEmpty ? 'Karşındaki kişi' : name} şu an ara verdi. Sözünü dönünce görecek.'
      : '${name.isEmpty ? 'This person' : name} is taking a break and will see your words later.';
  String get incognitoOverTitle =>
      isTurkish ? 'Seni gizli tuttuk' : 'We kept you hidden';
  String get incognitoOverBody => isTurkish
      ? 'Deluxe planın bitti, görünmezlik de. Sen seçene kadar kimse seni görmez, sen de yeni kişi görmezsin.'
      : 'Your Deluxe plan ended, and incognito with it. Until you choose, nobody finds you and you meet nobody new.';
  String get incognitoPlan => isTurkish ? 'Deluxe’a bak' : 'See Deluxe';
  String get incognitoLocked => isTurkish
      ? 'Görünmezlik Deluxe planına dahildir.'
      : 'Incognito is part of the Deluxe plan.';
  String get presenceSave => isTurkish ? 'Kaydet' : 'Save';
  String get presenceSaved =>
      isTurkish ? 'Görünürlüğün kaydedildi.' : 'Your visibility was saved.';
  String presenceError(String code) => switch (code) {
        'premiumRequired' => incognitoLocked,
        'incomplete' => isTurkish
            ? 'Önce profiline doğum tarihini ekle.'
            : 'Add your birth date to your profile first.',
        _ => isTurkish
            ? 'Kaydedilemedi. Tekrar deneyebilirsin.'
            : 'It was not saved. Please try again.',
      };
  String get careTitle =>
      isTurkish ? 'Bu söz kırıcı olabilir' : 'These words may hurt';
  String get careBody => isTurkish
      ? 'Karşındaki kişi bunu okuyunca ne hisseder? İstersen değiştir.'
      : 'How will the other person feel reading this? You can change it.';
  String get careSend => isTurkish ? 'Yine de gönder' : 'Send anyway';
  String get careEdit => isTurkish ? 'Düzelt' : 'Change it';
  String get careBothered =>
      isTurkish ? 'Rahatsız etti mi?' : 'Did this bother you?';
  String get careReport =>
      isTurkish ? 'Bildir ya da engelle' : 'Report or block';
  String get careMoney => isTurkish
      ? 'Tanımadığın birine para, hesap ya da kart bilgisi gönderme.'
      : 'Never send money, account or card details to someone you do not know.';
  String get careLink => isTurkish
      ? 'Tanımadığın birinin bağlantısını açarken dikkatli ol. Şifreni hiçbir sayfaya yazma.'
      : 'Be careful with links from someone you do not know. Never enter your password.';
  String get voiceLine => isTurkish ? 'Sesli mesaj' : 'Voice message';
  String get voiceRecord =>
      isTurkish ? 'Sesli mesaj kaydet' : 'Record a voice message';
  String get voiceStop => isTurkish ? 'Durdur' : 'Stop';
  String voicePlay(int seconds) => isTurkish
      ? 'Sesli mesajı dinle, $seconds saniye'
      : 'Play the voice message, $seconds seconds';
  String get voiceDelete => isTurkish ? 'Kaydı sil' : 'Delete recording';
  String get voiceHeld =>
      isTurkish ? 'Bırakınca dinleyebilirsin' : 'Let go to listen first';
  String get voiceFree =>
      isTurkish ? 'Bitince düğmeye dokun' : 'Tap the button when done';
  String get voiceLocked => isTurkish
      ? 'Sesler, fotoğraflarınız karşılıklı açılınca açılır.'
      : 'Voices open once you can both see each other’s photos.';
  String get voiceReady => isTurkish
      ? 'Mikrofon hazır. Şimdi basılı tutup konuş.'
      : 'The microphone is ready. Hold the button and speak.';
  String get voiceNoMicrophone => isTurkish
      ? 'Sesli mesaj için telefonunun ayarlarından NOX’a mikrofon izni ver.'
      : 'To send a voice message, allow NOX to use the microphone in your phone’s settings.';
  String get voiceTooShort => isTurkish
      ? 'Çok kısa oldu. Basılı tutup konuş.'
      : 'That was too short. Hold the button and speak.';
  String get voiceNotRecorded => isTurkish
      ? 'Ses kaydedilemedi. Tekrar deneyebilirsin.'
      : 'Nothing was recorded. Please try again.';
  String get voiceFailed => isTurkish
      ? 'Ses açılamadı. Tekrar dokun.'
      : 'It could not be played. Tap again.';
  String get careTooFast => isTurkish
      ? 'Çok hızlı yazdın. Biraz bekleyip tekrar gönderebilirsin.'
      : 'That was fast. Wait a moment and send it again.';

  /// The hour for today, the day before that.
  String shortTime(DateTime at, {DateTime? now}) {
    final full = dateTime(at), today = dateTime(now ?? DateTime.now());
    return full.substring(0, 10) == today.substring(0, 10)
        ? full.substring(11)
        : full.substring(0, 5);
  }

  String unreadChats(int n) => isTurkish
      ? '$n sohbette yenilik var'
      : '$n ${n == 1 ? 'chat has' : 'chats have'} news';
  String unreadNews(int n) => isTurkish ? '$n yeni' : '$n new';
  String get chatTurn => isTurkish ? 'Sıra sende' : 'Your turn';
  String get chatWaiting => isTurkish ? 'Sıra onda' : 'Their turn';
  String chatLine(InboxEntry entry) {
    final text = entry.voice == null ? entry.text : voiceLine;
    if (text != null) {
      return entry.mine ? '${isTurkish ? 'Sen' : 'You'}: $text' : text;
    }
    if (entry.status == DiscoverySessionStatus.revealed) {
      return isTurkish
          ? 'Fotoğraflarınız artık birbirinize açık.'
          : 'You can see each other’s photos now.';
    }
    if (entry.status == DiscoverySessionStatus.hiddenChat) {
      return isTurkish
          ? 'Gizli sohbetiniz açıldı. İlk sözü sen söyle.'
          : 'Your hidden chat is open. Say the first word.';
    }
    if (entry.opened) {
      return isTurkish
          ? 'Cevaplarınız açıldı. Gel, birlikte bak.'
          : 'Both answers are open. Come and see.';
    }
    if (!entry.turn) {
      return isTurkish
          ? 'Cevabını verdin, onunkini bekliyorsun.'
          : 'You answered and wait for theirs.';
    }
    return isTurkish
        ? 'Bu soruya senin cevabın bekleniyor.'
        : 'This question waits for your answer.';
  }

  String get membersTitle => isTurkish ? 'Üyeler' : 'Members';
  String get membersSearch =>
      isTurkish ? 'Ad, e-posta veya üye kimliği' : 'Name, email or member id';
  String get membersFind => isTurkish ? 'Ara' : 'Search';
  String get membersNone => isTurkish ? 'Üye bulunamadı' : 'No member found';
  String get membersFailed =>
      isTurkish ? 'Arama yapılamadı' : 'The search did not work';
  String get memberRestricted => isTurkish ? 'Hesap kısıtlı' : 'Restricted';
  String get memberManage => isTurkish ? 'Yönet' : 'Manage';
  String memberPlan(MembershipPlan plan, DateTime? until,
      ({int swipes, int specials, int boosts}) extras) {
    final end = plan == MembershipPlan.free
        ? ''
        : until == null
            ? (isTurkish ? ' (süresiz)' : ' (no end)')
            : ' (${dateTime(until)})';
    return [
      '${grantPlanName(plan)}$end',
      if (extras.swipes > 0) '${grantExtra('swipes')} ${extras.swipes}',
      if (extras.specials > 0) '${grantExtra('specials')} ${extras.specials}',
      if (extras.boosts > 0) '${grantExtra('boosts')} ${extras.boosts}',
    ].join(' · ');
  }

  String get grantTitle =>
      isTurkish ? 'Plan veya hak ver' : 'Give a plan or extras';
  String get grantPlan => 'Plan';
  String grantPlanName(MembershipPlan? plan) => switch (plan) {
        null => isTurkish ? 'Aynı kalsın' : 'Keep as it is',
        MembershipPlan.free => isTurkish ? 'Ücretsiz' : 'Free',
        MembershipPlan.basic => 'Basic',
        MembershipPlan.deluxe => 'Deluxe',
      };
  String get grantHowLong => isTurkish ? 'Süre' : 'How long';
  String grantDays(int? days) => switch (days) {
        null => isTurkish ? 'Süresiz' : 'No end',
        365 => isTurkish ? '1 yıl' : '1 year',
        _ => _days(days),
      };
  String grantExtra(String key) => switch (key) {
        'swipes' => isTurkish ? 'Kaydırma' : 'Swipes',
        'specials' => isTurkish ? 'Özel İlgi' : 'Special interest',
        _ => 'Boost',
      };
  String get grantNone => isTurkish ? 'Yok' : 'None';
  String get grantApply => isTurkish ? 'Ver' : 'Give';
  String get grantDone => isTurkish ? 'Kaydedildi.' : 'Saved.';
  String get photoRemove => isTurkish ? 'Kaldır' : 'Remove';
  String get photoIsRemoved => isTurkish ? 'Gizli' : 'Hidden';
  String get photoRemoved => isTurkish
      ? 'Fotoğraf başkalarından gizlendi.'
      : 'The photo is hidden from others.';
  String get photoRemoveTitle =>
      isTurkish ? 'Fotoğraf kaldırılsın mı?' : 'Remove this photo?';
  String get photoRemoveBody => isTurkish
      ? 'Başka kimse göremez. Üye kendi profilinde reddedildiğini görür.'
      : 'Nobody else can see it. The member sees that it was rejected.';
  String get textsClear =>
      isTurkish ? 'Profil yazılarını sil' : 'Clear profile texts';
  String get textsClearTitle =>
      isTurkish ? 'Yazılar silinsin mi?' : 'Clear the texts?';
  String get textsClearBody => isTurkish
      ? 'Kartındaki söz, hakkında yazısı ve kişisel yanıtı silinir. Geri alınamaz, üye yenisini yazabilir.'
      : 'The line on the card, the bio and the personal answer are deleted. This cannot be undone; the member can write new ones.';
  String get textsCleared => isTurkish ? 'Yazılar silindi.' : 'Texts cleared.';
  String get erase => isTurkish ? 'Hesabı kalıcı sil' : 'Erase account';
  String eraseTitle(String member) =>
      isTurkish ? '$member silinsin mi?' : 'Erase $member?';
  String eraseBody({required bool restricted}) => isTurkish
      ? 'Profili, fotoğrafları, eşleşmeleri ve bütün sohbetleri kalıcı olarak silinir. Geri alınamaz. ${restricted ? 'Kısıtlama sürdükçe aynı e-postayla dönemez.' : 'Aynı e-postayla yeniden kayıt olabilir. Dönmesini istemiyorsan önce hesabı kapat.'}'
      : 'The profile, photos, matches and all chats are deleted for good. This cannot be undone. ${restricted ? 'While the restriction lasts the same email cannot return.' : 'The same email can sign up again. Close the account first to prevent that.'}';
  String get erased => isTurkish ? 'Hesap silindi.' : 'The account is erased.';

  String get photoSwitchTitle =>
      isTurkish ? 'İlkini Keşfet’te göster' : 'Show the first in Discover';
  String get photoSwitchBody => isTurkish
      ? 'Yalnızca tahmin edene açılır.'
      : 'It opens only for those who guess.';
  String get photoSwitchEmpty => isTurkish
      ? 'Bir fotoğraf eklediğinde görünmeye başlar.'
      : 'It will show once you add a photo.';
  String get photoSwitchFailed => isTurkish
      ? 'Seçimin kaydedilemedi. Tekrar dene.'
      : 'Your choice was not saved. Try again.';
  String get guessAsk => isTurkish ? 'Bunu ona sor' : 'Ask about it';
  String guessTopic(String option) => isTurkish
      ? '“${profileOption(option)}” demişsin. Biraz anlatsana?'
      : 'You said “${profileOption(option)}”. Tell me more?';
  String get reasonTogether => isTurkish ? 'Birleştiren' : 'In common';
  String get reasonApart => isTurkish ? 'Ayıran' : 'Different';
  String reasonShared(String key, String option) => isTurkish
      ? '${_topic(key)}: ikiniz de “${profileOption(option)}”.'
      : '${_topic(key)}: both “${profileOption(option)}”.';
  String reasonDiffers(String key, String mine, String theirs) => isTurkish
      ? '${_topic(key)}: sen “${profileOption(mine)}”, o “${profileOption(theirs)}”.'
      : '${_topic(key)}: you “${profileOption(mine)}”, they “${profileOption(theirs)}”.';
  String discoveryCommonGround(int count) => isTurkish
      ? '$count ortak noktanız var'
      : 'You have $count ${count == 1 ? 'thing' : 'things'} in common';
  String get matchFeedbackTitle => isTurkish ? 'Eşleştiniz!' : 'It’s a match!';
  String get matchFeedbackBody => isTurkish
      ? 'Artık birbirinizi keşfedebilirsiniz.'
      : 'You can now discover each other.';
  String get matchFeedbackViewMatches =>
      isTurkish ? 'Eşleşmelerime Git' : 'Go to my matches';
  String get matchFeedbackContinue => isTurkish ? 'Devam Et' : 'Continue';
  String matchesCardSemantics(String name, int? age, String? city) {
    final details = [
      name,
      if (age != null) '$age ${isTurkish ? 'yaşında' : 'years old'}',
      if (city != null) city,
    ];
    return '${details.join(', ')}. ${isTurkish ? 'Eşleştiğin kişi.' : 'Your match.'}';
  }

  String get discoveryEmpty => isTurkish
      ? 'Şimdilik burada sessizlik var.'
      : 'It is quiet here for now.';
  String get discoveryEmptyBody => isTurkish
      ? 'NOX\'ta yeni insanlar ortaya çıktıkça burada olacaklar.'
      : 'New people will appear here as they join NOX.';
  String get discoveryError =>
      isTurkish ? 'Bir şeyler ters gitti.' : 'Something went wrong.';
  String get discoveryLoadMore => isTurkish ? 'Daha fazlasını gör' : 'See more';
  String get windowsTitle =>
      isTurkish ? 'Penceresini sana açanlar' : 'Windows open for you';
  String windowsCount(int count) => isTurkish
      ? '$count kişi sana bakıyor'
      : '$count ${count == 1 ? 'person is' : 'people are'} looking at you';
  String get windowsAll => isTurkish ? 'Tümü' : 'All';
  String get windowsUnlock => isTurkish ? 'Kim onlar?' : 'Who are they?';
  String get windowsHidden => isTurkish
      ? 'Seni beğenen biri. Kim olduğunu Deluxe planında görebilirsin.'
      : 'Someone likes you. See who with the Deluxe plan.';
  String get windowsLikesYou => isTurkish ? 'Seni beğendi' : 'Likes you';
  String get windowsLikeBack =>
      isTurkish ? 'Benim de İlgimi Çekti' : 'I\'m interested too';
  String get windowsProfile => isTurkish ? 'Profiline Bak' : 'See profile';
  String get discoveryIncomingTitle =>
      isTurkish ? 'Sana İlgi Var' : 'You Have Interest';
  String get incomingInterestsTitle =>
      isTurkish ? 'Sana İlgi Gösterenler' : 'People interested in you';
  String get incomingPremiumBody => isTurkish
      ? 'Belki de aradığın kişi seni çoktan fark etti. Kim olduklarını Deluxe planında görebilirsin.'
      : 'Maybe the person you seek has already noticed you. Deluxe shows you who they are.';
  String get incomingLikeLabel => isTurkish ? 'İlgimi Çekti' : 'Interested';
  String discoveryIncomingLikes(int count) => isTurkish
      ? '$count kişi seni beğendi.'
      : '$count ${count == 1 ? 'person likes' : 'people like'} you.';
  String discoveryIncomingSpecialInterests(int count) => isTurkish
      ? '$count kişi sana Özel İlgi gönderdi.'
      : '$count ${count == 1 ? 'person sent' : 'people sent'} you Special Interest.';
  String get discoveryIncomingEmptyTitle => isTurkish
      ? 'Henüz sana ulaşan bir ilgi yok.'
      : 'No interest has reached you yet.';
  String get discoveryIncomingEmptyBody => isTurkish
      ? 'Belki de ilk kıvılcım birazdan gelir.'
      : 'Maybe the first spark is just around the corner.';
  String get discoveryIncomingContinue =>
      isTurkish ? 'Keşfetmeye Devam Et' : 'Keep discovering';
  String get discoveryIncomingView =>
      isTurkish ? 'İlgileri Gör' : 'View interests';
  String get discoveryIncomingViewPremium =>
      isTurkish ? 'Seni Beğenenleri Gör' : 'See who likes you';
  String get discoveryIncomingUnavailable => isTurkish
      ? 'İlgiler şu anda yüklenemiyor.'
      : 'Interests cannot be loaded right now.';
  String get discoveryIncomingRetry => isTurkish ? 'Tekrar dene' : 'Try again';
  String discoveryIncomingSemantic(int likes, int specialInterests, bool empty) => empty
      ? '$discoveryIncomingTitle. $discoveryIncomingEmptyTitle $discoveryIncomingEmptyBody'
      : '$discoveryIncomingTitle. ${discoveryIncomingLikes(likes)}${specialInterests == 0 ? '' : ' ${discoveryIncomingSpecialInterests(specialInterests)}'}';
  String get discoveryPass => isTurkish ? 'Geç' : 'Pass';
  String get discoveryLike => isTurkish ? 'İlgimi Çekti' : 'I\'m interested';
  String get discoverySpecialInterest =>
      isTurkish ? 'Özel İlgi' : 'Special Interest';
  String get discoverySpecialInterestBody => isTurkish
      ? 'Bu kişiye diğerlerinden farklı olduğunu hissettir.'
      : 'Let this person know they stand out from the rest.';
  String get discoverySpecialInterestPremiumNote => isTurkish
      ? 'Özel İlgi, Basic ve Deluxe planlarında var. Tek seferlik paketle de alabilirsin.'
      : 'Special Interest comes with the Basic and Deluxe plans, or as a one-time pack.';
  String discoveryFilters(int count) => isTurkish
      ? count == 0
          ? 'Filtreler'
          : 'Filtreler, $count açık'
      : count == 0
          ? 'Filters'
          : 'Filters, $count on';
  String get discoveryBoostOn =>
      isTurkish ? 'NOX, şu an öne çıkıyorsun' : 'NOX, you are boosted now';
  String get discoveryBoosted => isTurkish ? 'Öne çıkan' : 'Boosted';
  String tripOn(String city) =>
      isTurkish ? '$city keşfediliyor' : 'Discovering $city';
  String tripEmpty(String city) => isTurkish
      ? '$city çevresinde kimse çıkmadı.'
      : 'Nobody new around $city.';
  String get tripEmptyBody => isTurkish
      ? 'Mesafeyi artırabilir ya da kendi şehrine dönebilirsin.'
      : 'Widen the distance or go back to your own city.';
  String get discoveryFilteredEmpty => isTurkish
      ? 'Bu filtrelere uyan kimse çıkmadı.'
      : 'Nobody matches these filters.';
  String get discoveryFilteredEmptyBody => isTurkish
      ? 'Birini gevşetirsen yeni kişiler görebilirsin.'
      : 'Loosen one of them to see more people.';
  String get discoveryChangeFilters =>
      isTurkish ? 'Filtreleri Değiştir' : 'Change filters';
  String discoverySwipesLeft(int count) =>
      isTurkish ? 'Kalan kaydırma hakkın: $count' : 'Swipes left: $count';
  String discoverySpecialLimit(int limit) => isTurkish
      ? 'Bugünkü $limit Özel İlgi hakkını kullandın. Yarın yenilenir.'
      : 'You have used today’s $limit Special Interest. It refills tomorrow.';
  String get discoveryUndo =>
      isTurkish ? 'Son geçişi geri al' : 'Undo last pass';
  String get discoveryUndoPlans => isTurkish
      ? 'Geri alma, Basic ve Deluxe planlarında var.'
      : 'Undo comes with the Basic and Deluxe plans.';
  String get discoveryPlans => isTurkish ? 'Planlar' : 'Plans';
  String get discoveryExplorePremium =>
      isTurkish ? 'Premium\'u Keşfet' : 'Explore Premium';
  String get discoveryNotNow => isTurkish ? 'Şimdi Değil' : 'Not now';
  String get discoverySpecialInterestReasonTitle => isTurkish
      ? 'Neden özellikle ilgini çekti?'
      : 'Why did they especially catch your interest?';
  String get discoverySpecialInterestReasonBody => isTurkish
      ? 'Bir neden seç. Bu, gönderdiğin Özel İlgi\'yi daha anlamlı hale getirir.'
      : 'Choose a reason. It makes the Special Interest you send more meaningful.';
  String get discoveryChooseReason =>
      isTurkish ? 'Bir neden seç.' : 'Choose a reason.';
  String discoverySpecialInterestReason(SpecialInterestReason reason) =>
      switch (reason) {
        SpecialInterestReason.personality =>
          isTurkish ? 'Kişiliği' : 'Personality',
        SpecialInterestReason.humor => isTurkish ? 'Mizahı' : 'Humor',
        SpecialInterestReason.music =>
          isTurkish ? 'Müzik zevki' : 'Music taste',
        SpecialInterestReason.lifestyle =>
          isTurkish ? 'Yaşam tarzı' : 'Lifestyle',
        SpecialInterestReason.profileEnergy =>
          isTurkish ? 'Profil enerjisi' : 'Profile energy',
        SpecialInterestReason.overall =>
          isTurkish ? 'Genel olarak ilgimi çekti' : 'I\'m interested overall',
      };
  String get discoverySpecialInterestSend =>
      isTurkish ? 'Özel İlgi Gönder' : 'Send Special Interest';
  String get discoverySpecialInterestSent =>
      isTurkish ? 'Özel İlgi gönderildi.' : 'Special Interest sent.';
  String get discoverySpecialInterestFailed => isTurkish
      ? 'Özel İlgi gönderilemedi. Tekrar deneyin.'
      : 'Special Interest could not be sent. Please try again.';
  String get discoverySpecialInterestLoading =>
      isTurkish ? 'Yükleniyor.' : 'Loading.';
  String discoveryReasonSelectionSemantics(
          SpecialInterestReason reason, bool selected) =>
      '${discoverySpecialInterestReason(reason)}, ${selected ? (isTurkish ? 'seçildi' : 'selected') : (isTurkish ? 'seçilmedi' : 'not selected')}';
  String get discoveryProfile => isTurkish ? 'Profil' : 'Profile';
  String get discoveryAnonymous => isTurkish ? 'NOX üyesi' : 'NOX member';
  String get discoveryAbout => isTurkish ? 'Hakkında' : 'About';
  String get discoveryAttraction =>
      isTurkish ? 'Onu etkileyenler' : 'What draws them in';
  String get discoveryWeekend => isTurkish ? 'Hafta sonu' : 'Weekend';
  String get discoveryPersonality => isTurkish ? 'Kişilik' : 'Personality';
  String get discoveryFreeTime => isTurkish ? 'Boş zaman' : 'Free time';
  String get discoveryDate => isTurkish ? 'Buluşma tarzı' : 'Date style';
  String get discoveryConversation => isTurkish ? 'Sohbet' : 'Conversation';
  String get discoveryLifeGoals => isTurkish ? 'Hayat hedefleri' : 'Life goals';
  String get discoveryMusic => isTurkish ? 'Müzik' : 'Music';
  String get discoveryTravel => isTurkish ? 'Seyahat' : 'Travel';
  String get discoveryConnection => isTurkish ? 'Bağ kurmak' : 'Connection';
  String get discoveryReport =>
      isTurkish ? 'Profil hakkında bildir' : 'Report profile';
  String get discoveryBlock => isTurkish ? 'Engelle' : 'Block';
  String discoverySemantic(
          String? name, int? age, String? city, List<String> tags) =>
      '${name ?? discoveryAnonymous}${age == null ? '' : ', $age'}${city == null ? '' : ', $city'}. ${tags.join(', ')}';

  String get safetyOptions =>
      isTurkish ? 'Profil seçenekleri' : 'Profile options';
  String get safetyCancel => isTurkish ? 'Vazgeç' : 'Cancel';
  String get safetyBlockTitle =>
      isTurkish ? 'Bu kişiyi engellemek istiyor musun?' : 'Block this person?';
  String get safetyBlockBody => isTurkish
      ? 'Engellediğinde bu kişi Keşfet’te tekrar karşına çıkmaz.'
      : "When you block someone, they won't appear in Discovery again.";
  String get safetyBlocked =>
      isTurkish ? 'Bu kişi engellendi.' : 'This person has been blocked.';
  String get safetyReportTitle => isTurkish
      ? 'Bu kullanıcıyı neden bildiriyorsun?'
      : 'Why are you reporting this person?';
  String get safetyConfidential => isTurkish
      ? 'Kim olduğun bu kişiye söylenmez. Ekibimiz inceleme için aranızdaki son mesajları görebilir.'
      : 'We never tell this person who you are. To review it, our team may read the latest messages between you.';
  String get safetyDetails => isTurkish
      ? 'Biraz daha anlatmak ister misin?'
      : 'Would you like to share more?';
  String get safetyDetailsHint => isTurkish
      ? 'İstersen yaşadığın durumu kısaca anlatabilirsin.'
      : 'You can briefly describe what happened.';
  String get safetyAlsoBlock =>
      isTurkish ? 'Bu kişiyi aynı zamanda engelle' : 'Also block this person';
  String get safetySubmit => isTurkish ? 'Bildirim gönder' : 'Submit report';
  String get safetyReceived =>
      isTurkish ? 'Bildirim alındı.' : 'Report received.';
  String get safetyFailed => isTurkish
      ? 'İşlem tamamlanamadı. Tekrar dene.'
      : 'The action could not be completed. Please try again.';
  String reportReason(ReportReason reason) => switch (reason) {
        ReportReason.harassment => isTurkish
            ? 'Taciz veya rahatsız edici davranış'
            : 'Harassment or unwanted behavior',
        ReportReason.inappropriateMessages =>
          isTurkish ? 'Uygunsuz mesajlar' : 'Inappropriate messages',
        ReportReason.fakeProfile => isTurkish ? 'Sahte profil' : 'Fake profile',
        ReportReason.sexualContent =>
          isTurkish ? 'Cinsel içerik' : 'Sexual content',
        ReportReason.threat => isTurkish
            ? 'Tehdit veya güvenlik endişesi'
            : 'Threat or safety concern',
        ReportReason.scam =>
          isTurkish ? 'Dolandırıcılık / para isteme' : 'Scam or money request',
        ReportReason.inappropriatePhoto =>
          isTurkish ? 'Uygunsuz fotoğraf' : 'Inappropriate photo',
        ReportReason.spam => isTurkish ? 'Spam' : 'Spam',
        ReportReason.underage =>
          isTurkish ? '18 yaşından küçük' : 'Under 18 years old',
        ReportReason.childSafety => isTurkish
            ? 'Çocuk istismarı veya çocuğa zarar'
            : 'Child abuse or harm to a child',
        ReportReason.other => isTurkish ? 'Diğer' : 'Other'
      };

  String authSwitchPrompt({required bool login}) => login
      ? (isTurkish ? 'Hesabın yok mu?' : 'New here?')
      : (isTurkish ? 'Zaten hesabın var mı?' : 'Already have an account?');
  String passwordVisibility({required bool hidden}) => hidden
      ? (isTurkish ? 'Şifreyi göster' : 'Show password')
      : (isTurkish ? 'Şifreyi gizle' : 'Hide password');
  String get resetPrompt => isTurkish
      ? 'E-posta adresini yaz, şifreni yenilemen için bir bağlantı gönderelim.'
      : 'Enter your e-mail and we will send a link to reset your password.';

  String onboardingTitle(int index) => switch (index) {
        0 => isTurkish
            ? 'Fotoğraftan önce kişiyi tanı.'
            : 'Know the person before the photo.',
        1 => isTurkish ? 'Önce konuş.' : 'Talk first.',
        2 => isTurkish ? 'Kimyayı hisset.' : 'Feel the chemistry.',
        _ => isTurkish
            ? 'Tanışmanın daha iyi bir yolu var.'
            : 'There is a better way to meet.',
      };

  String onboardingBody(int index) => switch (index) {
        0 => isTurkish
            ? 'NOX, insanları yalnızca görünüşlerine göre değil, düşünceleri ve kişilikleri üzerinden keşfetmeni sağlar.'
            : 'NOX helps you discover people through their thoughts and personality, not only their appearance.',
        1 => isTurkish
            ? 'Karşındakini görmeden sohbet etmeye başla, aranızda gerçek bir bağ olup olmadığını keşfet.'
            : 'Start talking before you see each other and find out whether there is a real connection.',
        2 => isTurkish
            ? 'Birbirinizi gerçekten merak ettiğinizde profillerinizi karşılıklı olarak açın.'
            : 'When curiosity is mutual, reveal your profiles together.',
        _ => isTurkish
            ? "NOX'ta amaç daha fazla kişiyle eşleşmek değil, doğru insanlarla daha anlamlı bağlantılar kurmak."
            : 'NOX is not about more matches. It is about more meaningful connections with the right people.',
      };
}

class _NoxLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _NoxLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.supportedLocales.contains(Locale(locale.languageCode));

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(_NoxLocalizationsDelegate old) => false;
}
