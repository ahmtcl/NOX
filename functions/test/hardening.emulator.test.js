'use strict';
// Rules hardening: adults-only profiles, honest emailVerified, server-owned
// interactions and image-only bounded Storage uploads.
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const wipe = require('./wipe');
const adminApp = require('firebase-admin/app');
const {getFirestore: adminFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth: adminAuth} = require('firebase-admin/auth');
const {initializeApp, deleteApp} = require('firebase/app');
const {getAuth, connectAuthEmulator, signInWithEmailAndPassword} = require('firebase/auth');
const {getFirestore, connectFirestoreEmulator, doc, setDoc, updateDoc, serverTimestamp, writeBatch,
  Timestamp: ClientTimestamp, setLogLevel, terminate} = require('firebase/firestore');
const {getStorage, connectStorageEmulator, ref, uploadBytes} = require('firebase/storage');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST)
  throw Error('Demo Auth/Firestore/Storage emulators required');
const admin = adminApp.initializeApp({projectId: project});
const db = adminFirestore(admin), auth = adminAuth(admin), clients = {};
setLogLevel('silent');

async function forbidden(promise) {
  await assert.rejects(promise, e => /permission|unauthorized/i.test(`${e.code} ${e.message}`));
}
function yearsAgo(years, extraDays = 0) {
  const now = new Date();
  return ClientTimestamp.fromDate(new Date(Date.UTC(
    now.getUTCFullYear() - years, now.getUTCMonth(), now.getUTCDate() + extraDays)));
}
function profile(uid, extra = {}) {
  return {uid, displayName: 'N', createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...extra};
}

before(async () => {
  for (const uid of ['a', 'b']) {
    try { await auth.createUser({uid, email: `${uid}@test.invalid`, password: 'EmulatorPass123!'}); }
    catch (e) { if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(e.code)) throw e; }
    await auth.updateUser(uid, {emailVerified: false});
    const app = initializeApp({projectId: project, apiKey: 'demo-key', storageBucket: `${project}.appspot.com`}, `hardening-${uid}`);
    const userAuth = getAuth(app);
    connectAuthEmulator(userAuth, `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`, {disableWarnings: true});
    await signInWithEmailAndPassword(userAuth, `${uid}@test.invalid`, 'EmulatorPass123!');
    const userDb = getFirestore(app), [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(':');
    connectFirestoreEmulator(userDb, host, Number(port));
    const storage = getStorage(app), [sHost, sPort] = process.env.FIREBASE_STORAGE_EMULATOR_HOST.split(':');
    connectStorageEmulator(storage, sHost, Number(sPort));
    clients[uid] = {app, auth: userAuth, db: userDb, storage};
  }
});
beforeEach(async () => {
  await wipe();
});
after(async () => {
  for (const c of Object.values(clients)) { await terminate(c.db); await deleteApp(c.app); }
  await adminApp.deleteApp(admin);
});

test('profile creation requires an adult birth date and a plausible age', async () => {
  const p = doc(clients.a.db, 'profiles/a');
  await forbidden(setDoc(p, profile('a')));
  await forbidden(setDoc(p, profile('a', {birthDate: yearsAgo(18, 1), age: 17})));
  await forbidden(setDoc(p, profile('a', {birthDate: yearsAgo(16), age: 16})));
  await forbidden(setDoc(p, profile('a', {birthDate: yearsAgo(30), age: 15})));
  await forbidden(setDoc(p, profile('a', {birthDate: '1990-01-01', age: 30})));
  await setDoc(p, profile('a', {birthDate: yearsAgo(18), age: 18}));
});

test('a recorded birth date cannot be changed and legacy profiles stay editable', async () => {
  await db.doc('profiles/a').set({uid: 'a', birthDate: Timestamp.fromDate(yearsAgo(25).toDate()), age: 25,
    createdAt: Timestamp.now(), updatedAt: Timestamp.now()});
  await forbidden(updateDoc(doc(clients.a.db, 'profiles/a'), {birthDate: yearsAgo(30)}));
  await forbidden(updateDoc(doc(clients.a.db, 'profiles/a'), {age: 12}));
  await updateDoc(doc(clients.a.db, 'profiles/a'), {displayName: 'Edited', updatedAt: serverTimestamp()});
  await db.doc('profiles/b').set({uid: 'b', createdAt: Timestamp.now(), updatedAt: Timestamp.now()});
  await updateDoc(doc(clients.b.db, 'profiles/b'), {displayName: 'Legacy', updatedAt: serverTimestamp()});
});

test('only profiles with a recorded adult birth date can be discoverable', async () => {
  const pub = (uid, extra) => setDoc(doc(clients[uid].db, `publicProfiles/${uid}`),
    {uid, discoveryEnabled: true, updatedAt: serverTimestamp(), ...extra});
  await db.doc('profiles/b').set({uid: 'b', createdAt: Timestamp.now()});
  await forbidden(pub('b', {age: 30}));
  await setDoc(doc(clients.b.db, 'publicProfiles/b'), {uid: 'b', discoveryEnabled: false, updatedAt: serverTimestamp()});
  await db.doc('profiles/a').set({uid: 'a', birthDate: Timestamp.fromDate(yearsAgo(25).toDate()), createdAt: Timestamp.now()});
  await forbidden(pub('a', {}));
  await forbidden(pub('a', {age: 15}));
  await pub('a', {age: 25});
});

test('a legacy member becomes discoverable by adding a birth date once', async () => {
  await db.doc('profiles/b').set({uid: 'b', createdAt: Timestamp.now(), updatedAt: Timestamp.now()});
  await db.doc('publicProfiles/b').set({uid: 'b', discoveryEnabled: true, updatedAt: Timestamp.now()});
  const edit = (birthDate, age) => {
    const batch = writeBatch(clients.b.db);
    batch.set(doc(clients.b.db, 'profiles/b'), {uid: 'b', birthDate, age, updatedAt: serverTimestamp()}, {merge: true});
    batch.set(doc(clients.b.db, 'publicProfiles/b'), {uid: 'b', age, updatedAt: serverTimestamp()}, {merge: true});
    return batch.commit();
  };
  await forbidden(edit(yearsAgo(17), 18));
  await edit(yearsAgo(28), 28);
  const shown = (await db.doc('publicProfiles/b').get()).data();
  assert.equal(shown.age, 28); assert.equal(shown.discoveryEnabled, true);
  await forbidden(edit(yearsAgo(29), 29));
});

test('a profile holds at most six photos', async () => {
  await db.doc('profiles/a').set({uid: 'a', createdAt: Timestamp.now()});
  const photos = n => Array.from({length: n}, (_, i) => `gs://demo-nox.appspot.com/users/a/photos/${i}.jpg`);
  await updateDoc(doc(clients.a.db, 'profiles/a'), {photoUrls: photos(6)});
  await forbidden(updateDoc(doc(clients.a.db, 'profiles/a'), {photoUrls: photos(7)}));
  await forbidden(updateDoc(doc(clients.a.db, 'profiles/a'), {photoUrls: 'x'}));
});

test('clients cannot self-assert a verified email address', async () => {
  const u = doc(clients.a.db, 'users/a');
  const base = {uid: 'a', email: 'a@test.invalid', createdAt: serverTimestamp(), updatedAt: serverTimestamp()};
  await forbidden(setDoc(u, {...base, emailVerified: true}));
  await setDoc(u, {...base, emailVerified: false});
  await auth.updateUser('a', {emailVerified: true});
  await clients.a.auth.currentUser.getIdToken(true);
  await updateDoc(u, {emailVerified: true, updatedAt: serverTimestamp()});
  await auth.updateUser('a', {emailVerified: false});
  await clients.a.auth.currentUser.getIdToken(true);
});

test('interactions are server-created and clients may only withdraw to pass', async () => {
  await forbidden(setDoc(doc(clients.a.db, 'interactions/a_b'), {fromUid: 'a', toUid: 'b', type: 'like',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp()}));
  // Squatting another pair's canonical id was the original attack.
  await forbidden(setDoc(doc(clients.a.db, 'interactions/b_a'), {fromUid: 'a', toUid: 'b', type: 'like',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp()}));
  await db.doc('interactions/a_b').set({fromUid: 'a', toUid: 'b', type: 'like',
    createdAt: Timestamp.now(), updatedAt: Timestamp.now()});
  const own = doc(clients.a.db, 'interactions/a_b');
  await forbidden(updateDoc(own, {type: 'specialInterest', specialInterestReason: 'humor'}));
  await forbidden(updateDoc(own, {type: 'pass', extra: true}));
  await forbidden(updateDoc(own, {type: 'pass', toUid: 'x'}));
  await forbidden(updateDoc(doc(clients.b.db, 'interactions/a_b'), {type: 'pass'}));
  await updateDoc(own, {type: 'pass', updatedAt: serverTimestamp()});
  await forbidden(updateDoc(own, {type: 'like'}));
});

test('identity texts, gender, preferences and report details are bounded', async () => {
  const p = doc(clients.a.db, 'profiles/a'), born = {birthDate: yearsAgo(30), age: 30};
  await forbidden(setDoc(p, profile('a', {...born, displayName: 'x'.repeat(41)})));
  await forbidden(setDoc(p, profile('a', {...born, bio: 'x'.repeat(501)})));
  await forbidden(setDoc(p, profile('a', {...born, gender: 'anything'})));
  await setDoc(p, profile('a', {...born, gender: 'woman', city: 'İzmir'}));
  const prefs = doc(clients.a.db, 'preferences/a');
  await forbidden(setDoc(prefs, {uid: 'a', preferredGender: 'x'}));
  await forbidden(setDoc(prefs, {uid: 'a', preferredAgeRange: [16, 30]}));
  await forbidden(setDoc(prefs, {uid: 'a', preferredAgeRange: [40, 30]}));
  await setDoc(prefs, {uid: 'a', preferredGender: 'man', preferredAgeRange: [25, 40]});
  const report = details => setDoc(doc(clients.a.db, `reports/${details.length}`), {reporterUid: 'a', reportedUid: 'b',
    reason: 'spam', status: 'pending', createdAt: serverTimestamp(), details});
  await forbidden(report('x'.repeat(501)));
  await report('x'.repeat(500));
});

test('every reason in the app can be reported, and no other', async () => {
  const source = require('node:fs').readFileSync(require('node:path').join(__dirname, '../../lib/features/safety/domain/safety_models.dart'), 'utf8');
  const reasons = /enum ReportReason \{([^}]+)\}/.exec(source)[1].split(',').map(name => name.trim()).filter(Boolean);
  assert.ok(reasons.includes('underage') && reasons.includes('childSafety'));
  const report = reason => setDoc(doc(clients.a.db, `reports/${reason}`), {reporterUid: 'a', reportedUid: 'b', reason, status: 'pending', createdAt: serverTimestamp()});
  for (const reason of reasons) await report(reason);
  await forbidden(report('madeUp'));
});
test('storage accepts only owner images up to 2 MB', async () => {
  const s = clients.a.storage, png = new Uint8Array([0x89, 0x50, 0x4e, 0x47]);
  await uploadBytes(ref(s, 'users/a/photo.png'), png, {contentType: 'image/png'});
  await forbidden(uploadBytes(ref(clients.b.storage, 'users/a/photo.png'), png, {contentType: 'image/png'}));
  // getRevealedPhoto cannot serve HEIC, so accepting it would strand the photo.
  await forbidden(uploadBytes(ref(s, 'users/a/photo.heic'), png, {contentType: 'image/heic'}));
  await forbidden(uploadBytes(ref(s, 'users/a/script.html'), png, {contentType: 'text/html'}));
  await forbidden(uploadBytes(ref(s, 'users/a/huge.jpg'), new Uint8Array(2 * 1024 * 1024 + 1), {contentType: 'image/jpeg'}));
});
