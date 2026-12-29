// Deletes a NOX account without the app. It proves the owner with a fresh
// sign-in and then calls the same `deleteAccount` function as the app.
import {initializeApp} from 'https://www.gstatic.com/firebasejs/12.9.0/firebase-app.js';
import {
  initializeAuth, inMemoryPersistence, browserPopupRedirectResolver, connectAuthEmulator, getAdditionalUserInfo,
  GoogleAuthProvider, OAuthProvider, revokeAccessToken, sendPasswordResetEmail, signInWithEmailAndPassword,
  signInWithPopup, signOut,
} from 'https://www.gstatic.com/firebasejs/12.9.0/firebase-auth.js';

const $ = id => document.getElementById(id);
const LOCAL = ['localhost', '127.0.0.1'].includes(location.hostname);
const TEXT = {
  tr: {
    title: {signIn: 'NOX hesabını sil', confirm: 'Hesabın silinsin mi?', done: 'Hesabın silindi'},
    working: 'Bir saniye…', deleting: 'Hesabın siliniyor. Bu sayfayı kapatma.',
    fill: 'E-posta adresini ve şifreni yaz.', fillEmail: 'Önce e-posta adresini yaz.',
    reset: 'Bu adresle bir hesap varsa şifre yenileme bağlantısı gönderildi. Yeni şifrenle buradan giriş yapabilirsin.',
    noAccount: 'Bu hesapla açılmış bir NOX hesabı yok. Kayıt olurken başka bir yol seçmiş olabilirsin.',
    again: 'Güvenlik için yeniden giriş yapman gerekiyor.', kept: 'Hesabına dokunulmadı.',
    credentials: 'E-posta veya şifre hatalı. Google ya da Apple ile kaydolduysan aşağıdaki düğmeyi kullan.',
    email: 'Geçerli bir e-posta adresi yaz.', many: 'Çok fazla deneme yapıldı. Biraz sonra tekrar dene.',
    network: 'Bağlantını kontrol edip tekrar dene.', blocked: 'Tarayıcın giriş penceresini engelledi. İzin verip tekrar dene.',
    disabled: 'Bu hesap devre dışı bırakılmış.', failed: 'Bir sorun oluştu. Lütfen tekrar dene.',
    unfinished: 'Silme tamamlanamadı. Tekrar dene; kaldığı yerden devam eder.',
  },
  en: {
    title: {signIn: 'Delete your NOX account', confirm: 'Delete this account?', done: 'Your account is deleted'},
    working: 'One moment…', deleting: 'Deleting your account. Keep this page open.',
    fill: 'Enter your email address and password.', fillEmail: 'Enter your email address first.',
    reset: 'If an account exists with this address, a password reset link is on its way. You can sign in here with the new password.',
    noAccount: 'There is no NOX account for this sign-in. You may have signed up another way.',
    again: 'For your safety, please sign in again.', kept: 'Your account was not changed.',
    credentials: 'The email or password is incorrect. If you signed up with Google or Apple, use the button below.',
    email: 'Enter a valid email address.', many: 'Too many attempts. Please try again later.',
    network: 'Check your connection and try again.', blocked: 'Your browser blocked the sign-in window. Allow it and try again.',
    disabled: 'This account has been disabled.', failed: 'Something went wrong. Please try again.',
    unfinished: 'The deletion did not finish. Try again; it continues where it stopped.',
  },
};
const CODES = {
  'auth/invalid-credential': 'credentials', 'auth/wrong-password': 'credentials', 'auth/user-not-found': 'credentials',
  'auth/invalid-email': 'email', 'auth/too-many-requests': 'many', 'auth/network-request-failed': 'network',
  'auth/popup-blocked': 'blocked', 'auth/user-disabled': 'disabled',
  'auth/popup-closed-by-user': '', 'auth/cancelled-popup-request': '',
};

let step = 'signIn', shown = ['', false], appleToken = null, auth, config;

for (const node of document.querySelectorAll('[data-en]')) node.dataset.tr = node.textContent;
function speak(language) {
  document.documentElement.lang = language;
  for (const node of document.querySelectorAll('[data-en]')) node.textContent = node.dataset[language];
  $('language').textContent = language === 'tr' ? 'English' : 'Türkçe';
  $('language').lang = language === 'tr' ? 'en' : 'tr';
  if (auth) auth.languageCode = language;
  render();
}
const words = () => TEXT[document.documentElement.lang];
function render() {
  $('title').textContent = document.title = words().title[step];
  $('message').textContent = shown[0] ? words()[shown[0]] : '';
  $('message').className = shown[1] ? 'bad' : '';
}
function say(key = '', bad = false) {
  shown = [key, bad];
  render();
  if (key) $('message').scrollIntoView({block: 'nearest'});
}
function go(next) {
  step = next;
  for (const id of ['signIn', 'confirm', 'done']) $(id).hidden = id !== next;
  say();
  $('title').focus();
}
function busy(on) {
  for (const node of document.querySelectorAll('.act button, .act input')) node.disabled = on;
}

// One action at a time; whatever goes wrong ends in a sentence.
async function run(key, action) {
  busy(true);
  say(key);
  try {
    await action(await ready());
  } catch (error) {
    say(CODES[error.code] ?? 'failed', true);
  } finally {
    busy(false);
  }
}

let starting;
function ready() {
  starting ??= (async () => {
    // Firebase Hosting serves the settings of the project it belongs to.
    config = LOCAL ? {apiKey: 'demo', projectId: 'demo-nox', authDomain: location.host}
      : await fetch('/__/firebase/init.json').then(answer => answer.json());
    // Nothing stays in the browser: this may be someone else's computer.
    const created = initializeAuth(initializeApp(config),
      {persistence: inMemoryPersistence, popupRedirectResolver: browserPopupRedirectResolver});
    if (LOCAL) connectAuthEmulator(created, 'http://127.0.0.1:9099', {disableWarnings: true});
    created.languageCode = document.documentElement.lang;
    return auth = created;
  })().catch(error => { starting = null; throw error; });
  return starting;
}

function confirmFor(user) {
  $('password').value = '';
  $('account').textContent = user.email ?? user.providerData[0]?.displayName ?? user.uid;
  go('confirm');
}

$('form').addEventListener('submit', event => {
  event.preventDefault();
  const email = $('email').value.trim(), password = $('password').value;
  $('email').ariaInvalid = String(!email);
  $('password').ariaInvalid = String(!password);
  if (!email || !password) return say('fill', true);
  run('working', async auth => confirmFor((await signInWithEmailAndPassword(auth, email, password)).user));
});

$('forgot').addEventListener('click', () => {
  const email = $('email').value.trim();
  $('email').ariaInvalid = String(!email);
  if (!email) { say('fillEmail', true); return $('email').focus(); }
  run('working', async auth => {
    await sendPasswordResetEmail(auth, email).catch(error => {
      if (error.code !== 'auth/user-not-found') throw error;
    });
    say('reset');
  });
});

for (const button of document.querySelectorAll('[data-provider]')) {
  button.addEventListener('click', () => run('working', async auth => {
    const apple = button.dataset.provider === 'apple.com';
    const provider = apple ? new OAuthProvider('apple.com') : new GoogleAuthProvider();
    if (!apple) provider.setCustomParameters({prompt: 'select_account'});
    const result = await signInWithPopup(auth, provider);
    // Signing in creates an account for a stranger; do not leave it behind.
    if (getAdditionalUserInfo(result)?.isNewUser) {
      await result.user.delete();
      return say('noAccount', true);
    }
    appleToken = apple ? OAuthProvider.credentialFromResult(result)?.accessToken : null;
    confirmFor(result.user);
  }));
}

$('delete').addEventListener('click', () => run('deleting', async auth => {
  const base = LOCAL ? `http://127.0.0.1:5001/${config.projectId}/europe-west1` : `https://europe-west1-${config.projectId}.cloudfunctions.net`;
  const token = await auth.currentUser.getIdToken();
  // Apple wants its token revoked, but that must not stop the deletion.
  if (appleToken) await revokeAccessToken(auth, appleToken).catch(() => {});
  appleToken = null;
  let answer;
  try {
    answer = await fetch(`${base}/deleteAccount`, {
      method: 'POST', headers: {'Content-Type': 'application/json', Authorization: `Bearer ${token}`}, body: '{"data":{}}',
    }).then(response => response.json());
  } catch {
    return say('unfinished', true);
  }
  if (answer.result?.deleted) {
    await signOut(auth);
    $('form').reset();
    return go('done');
  }
  if (answer.error?.message === 'recent-login-required') {
    await signOut(auth);
    go('signIn');
    return say('again', true);
  }
  say('unfinished', true);
}));

$('cancel').addEventListener('click', () => run('', async auth => {
  await signOut(auth);
  appleToken = null;
  go('signIn');
  say('kept');
}));

$('language').addEventListener('click', () => speak(document.documentElement.lang === 'tr' ? 'en' : 'tr'));
speak(location.pathname.startsWith('/delete-account') || !navigator.language.startsWith('tr') ? 'en' : 'tr');
