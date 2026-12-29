/// Draft texts that describe what the app does today. They need a legal review
/// before release, and an update whenever stored data changes.
typedef LegalSection = ({String title, String body});

const privacyTr = <LegalSection>[
  (
    title: 'Hangi bilgileri saklıyoruz',
    body:
        'E-posta adresin, adın, doğum tarihin, cinsiyetin, kimlerle tanışmak istediğin, istersen şehrin, sözün ve hakkında yazdıkların, profil yanıtların, fotoğrafların, gösterdiğin ilgiler, eşleşmelerin, soru yanıtların, mesajların, sesli mesajların, engellediğin kişiler ve gönderdiğin bildirimler, uygulamayı en son ne zaman açtığın, planın ve kalan hakların. Telefon bildirimlerine izin verirsen telefonunun bildirim adresi ve hangi bildirimleri istediğin.'
  ),
  (
    title: 'Kim neyi görür',
    body:
        'Keşfet’te diğer kişiler adını, avatarını, yaşını, şehrini, kartına yazdığın sözü ve profil yanıtlarını görür. Hakkında yazdıkların, insanlarda seni etkileyenler ve hafta sonu yanıtların yalnızca eşleştiğin kişilere açılır. Fotoğrafların ancak iki taraf da onay verdiğinde görünür. Tek istisnası senin seçimine bağlıdır: izin verirsen ilk fotoğrafın Keşfet’te buzlu gösterilir ve seninle ilgili bir soruya tahminde bulunan kişilere açılır. Bu izni profilinden istediğin zaman geri alabilirsin. Biri seni ilk tahminde bilip ilgi gösterirse bunu sana söyleriz. Doğum tarihin hiçbir kullanıcıya gösterilmez. Cinsiyetin profilinde yazmaz, ama avatarın cinsiyetine göre seçildiği için oradan anlaşılabilir. Ara verirsen eşleştiğin kişiler ara verdiğini görür, ne zaman döneceğini görmez. Başka bir şehirde keşfe çıkarsan kartında kendi şehrinin yanında o şehrin adı da yazar. Sesli mesajlar ancak fotoğraflar karşılıklı açıldıktan sonra gönderilebilir ve onları yalnızca o sohbetteki iki kişi dinler. Mikrofonu yalnızca sen kaydederken kullanırız. Bir kişiyi görmek istediğini, o da istemeden ona söylemeyiz. Yakınlık, yazdığınız şehirler arasındaki mesafeyle ölçülür; telefonunun konumunu istemeyiz. Bazı üyeler listelerini son günlerde uygulamayı açanlarla daraltabilir, ama ne zaman açtığını görmez.'
  ),
  (
    title: 'Neden kullanıyoruz',
    body:
        'Hesabını açmak, 18 yaş sınırını uygulamak, sana uygun kişileri göstermek, sohbetleri iletmek ve bildirimleri incelemek için kullanırız. Sen ya da konuştuğun kişi diğerini bildirirse, ekibimizden biri aranızdaki son mesajları okuyup sesli mesajları dinleyebilir, bildirilen kişinin profilini ve fotoğraflarını inceleyebilir. Başka sohbetlere bakmayız. Uygulama, kırıcı sözler, para istekleri ve bağlantılar için mesajı yalnızca telefonunda hazır bir listeyle karşılaştırır ve seni uyarır; bunun sonucu bize gönderilmez. Bilgilerini satmayız ve reklam için kullanmayız.'
  ),
  (
    title: 'Nerede saklanıyor',
    body:
        'Bilgilerin, bizim adımıza veri işleyen Google Firebase altyapısında saklanır. Sunucular yaşadığın ülkenin dışında olabilir. Telefon bildirimleri Google ve Apple üzerinden iletilir; içlerinde isim ya da mesaj bulunmaz. Uygulama beklenmedik biçimde kapanır ya da hata verirse Firebase Crashlytics’e bir hata raporu gider: hatanın türü ve uygulamanın neresinde olduğu, telefonunun modeli, sistem ve uygulama sürümü ve yalnızca bu raporlar için üretilen bir kurulum numarası. Raporda adın, e-postan, mesajların ya da fotoğrafların bulunmaz. Fotoğraf yüklerken konum bilgisi fotoğraftan silinir. Her fotoğraf, başkasına gösterilmeden önce Google Cloud Vision ile çıplaklık ve şiddet için, bir de içinde yüz olup olmadığına bakmak için otomatik olarak denetlenir. Bu denetim yüzünden kim olduğunu belirlemez. Aynı fotoğrafın başka bir hesapta kullanıldığını anlamak için fotoğrafın kısa bir özetini saklarız. Şüpheli ya da şikâyet edilen fotoğrafa ekibimizden biri bakabilir. Profilini doğrulamak istersen bir özçekim istenir. Bu fotoğraf da aynı otomatik denetimden geçer, sonra ekibimizden biri onu profil fotoğraflarınla karşılaştırır. Özçekimin kimseye gösterilmez ve karar verilince silinir. Yüzünden bir şablon ya da kimlik bilgisi çıkarmayız.'
  ),
  (
    title: 'Silme ve haklar',
    body:
        'Profilini istediğin zaman düzenleyebilirsin. Ayarlar’daki “Hesabımı sil” profilini, fotoğraflarını, eşleşmelerini ve sohbetlerini kalıcı olarak siler. Diğer kullanıcıların güvenliği için gönderilmiş bildirimler ve bunlar hakkında verilen kararlar saklanır. Askıya alınmış ya da kapatılmış bir hesabı silersen, aynı adresle yeniden açılmasını önlemek için e-posta adresinin okunamayan bir özeti kısıtlama bitene kadar tutulur. Bilgilerine erişme, düzeltme ve işlenmesine itiraz etme hakkın vardır.'
  ),
  (
    title: 'İletişim',
    body:
        'Gizlilikle ilgili sorularını, uygulama mağazasındaki NOX sayfasında yer alan destek adresine yazabilirsin.'
  ),
];

const privacyEn = <LegalSection>[
  (
    title: 'What we store',
    body:
        'Your email address, name, birth date, gender, who you would like to meet, city and bio if you add them, profile answers, photos, the interest you show, matches, question answers, messages, voice messages, people you block, reports you send, when you last opened the app, your plan and your remaining allowances. If you allow phone notifications, the notification address of your phone and which ones you want.'
  ),
  (
    title: 'Who sees what',
    body:
        'In discovery other people see your name, avatar, age, city, the line you write for your card and your profile answers. Your bio, what attracts you and your weekend answers open only to your matches. Your photos appear only after both people agree. The one exception is your choice: if you allow it, your first photo is shown frosted in discovery and opens for people who guess an answer about you. You can take this back in your profile at any time. If someone guesses you on the first try and shows interest, we tell you. Your birth date is never shown to any member. Your gender is not written on your profile, but it can be understood from your avatar, which matches it. If you take a break, your matches see that you are away, but not until when. If you discover another city, your card names that city next to your own. Voice messages can be sent only after both of you opened your photos, and only the two of you can hear them. We use the microphone only while you record. We do not tell someone that you want to see them unless they want it too. Distance is measured between the cities you both typed; we never ask for your phone’s location. Some members can narrow their list to people who opened the app in the last few days, but they never see when you did.'
  ),
  (
    title: 'Why we use it',
    body:
        'To run your account, enforce the 18+ rule, show suitable people, deliver chats and review reports. If you or the person you talk to reports the other, someone on our team may read and listen to the latest messages between you and look at the reported person’s profile and photos. We do not look at other chats. To warn you about hurtful words, requests for money and links, the app compares messages with a fixed list on your phone only; the result is not sent to us. We do not sell your data or use it for advertising.'
  ),
  (
    title: 'Where it is stored',
    body:
        'Your data is stored on Google Firebase, which processes it on our behalf. Servers may be outside your country. Phone notifications travel through Google and Apple and contain no names or messages. If the app closes unexpectedly or an error occurs, an error report goes to Firebase Crashlytics: the kind of error and where in the app it happened, your phone’s model, its system and app version, and an installation number made only for these reports. It does not contain your name, email, messages or photos. Location data is removed from photos when you upload them. Before anyone else sees a photo, Google Cloud Vision checks it automatically for nudity and violence and for whether it contains a face. This check does not identify you from your face. We keep a short fingerprint of each photo to notice the same picture on another account. Someone on our team may look at a photo that is doubtful or reported. If you choose to verify your profile, we ask for a selfie. It goes through the same automatic check, then someone on our team compares it with your profile photos. Your selfie is shown to no other member and is deleted once a decision is made. We do not derive a face template or identity from it.'
  ),
  (
    title: 'Deletion and rights',
    body:
        'You can edit your profile at any time. “Hesabımı sil” (Delete my account) in settings permanently erases your profile, photos, matches and chats. Submitted reports and the decisions made about them are kept to protect other members. If you delete a suspended or closed account, an unreadable digest of your email address is kept until the restriction ends, so that the account cannot be opened again with it. You have the right to access and correct your data and to object to its processing.'
  ),
  (
    title: 'Contact',
    body:
        'Send privacy questions to the support address on the NOX page in the app store.'
  ),
];

const termsTr = <LegalSection>[
  (
    title: 'Kimler kullanabilir',
    body:
        'NOX yalnızca 18 yaş ve üzeri kişiler içindir. Doğru yaş bilgisi vermeyi ve tek bir kişisel hesap kullanmayı kabul edersin. Girdiğin doğum tarihine göre 18 yaşından küçüksen hesabın o yaşa gireceğin güne kadar kapalı kalır; bunun için yalnızca o tarih tutulur.'
  ),
  (
    title: 'Birbirimize nasıl davranırız',
    body:
        'Taciz, tehdit, nefret söylemi, dolandırıcılık, istenmeyen cinsel içerik, sahte profil ve reklam yasaktır. Yalnızca sana ait olan ve paylaşma hakkına sahip olduğun fotoğrafları yükleyebilirsin. Bir kişinin mesajlarını veya fotoğraflarını izni olmadan paylaşma. Çocukların cinsel istismarına ilişkin her içerik ve davranış yasaktır; hesabı kalıcı olarak kapatır, durumu yetkili makamlara bildiririz.'
  ),
  (
    title: 'Bildirme ve engelleme',
    body:
        'Her sohbette ve profilde kişiyi bildirebilir veya engelleyebilirsin. Kurallara uymayan hesapları uyarabilir, bir süre askıya alabilir veya kapatabiliriz. Kurallara aykırı fotoğraf ve yazıları kaldırabiliriz. Nedenini uygulamada görürsün; yanlış olduğunu düşünürsen mağaza sayfasındaki destek adresine yazabilirsin.'
  ),
  (
    title: 'Güvenliğin',
    body:
        'Kullanıcıların kimliğini veya geçmişini doğrulamıyoruz. Doğrulama işareti yalnızca ilk profil fotoğrafının özçekimdeki kişiye benzediğini gösterir; adını, yaşını ya da niyetini doğrulamaz. İlk buluşmada herkese açık bir yer seç, bir yakınına haber ver ve kimseye para gönderme. Tehlikedeysen önce acil yardım hattını ara.'
  ),
  (
    title: 'Hizmet ve sorumluluk',
    body:
        'NOX’un kesintisiz çalışacağını veya eşleşme bulacağını garanti edemeyiz. Kanunun izin verdiği ölçüde, kullanıcıların davranışlarından sorumlu değiliz. Hesabını istediğin zaman Ayarlar’dan silebilirsin.'
  ),
];

const termsEn = <LegalSection>[
  (
    title: 'Who can use NOX',
    body:
        'NOX is only for people aged 18 and over. You agree to give your correct age and to use one personal account. If the birth date you give makes you younger than 18, your account stays closed until the day you turn 18; only that date is kept for this.'
  ),
  (
    title: 'How we treat each other',
    body:
        'Harassment, threats, hate speech, scams, unwanted sexual content, fake profiles and advertising are not allowed. Upload only photos that are yours and that you may share. Do not share anyone’s messages or photos without permission. Any content or conduct involving child sexual abuse is forbidden; we close the account for good and report it to the authorities.'
  ),
  (
    title: 'Reporting and blocking',
    body:
        'You can report or block a person from every chat and profile. We may warn, suspend or close accounts that break the rules. We may remove photos and texts that break them. You see the reason in the app, and if you think it is wrong you can write to the support address on the store page.'
  ),
  (
    title: 'Your safety',
    body:
        'We do not verify members’ identity or background. The verified mark only shows that the first profile photo looks like the person in a selfie; it does not confirm a name, an age or intentions. Meet in a public place first, tell someone you trust, and never send money. In danger, call emergency services first.'
  ),
  (
    title: 'Service and liability',
    body:
        'We cannot guarantee that NOX always works or that you will find a match. As far as the law allows, we are not liable for members’ conduct. You can delete your account in settings at any time.'
  ),
];
