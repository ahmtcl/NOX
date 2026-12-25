'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {getStorage} = require('firebase-admin/storage');
const sharp = require('sharp');
const {waiting, decide} = require('../photo-review');
const {judge} = require('../photo-check');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST) throw Error('Demo emulators required');
const admin = initializeApp({projectId: project, storageBucket: `${project}.appspot.com`}), db = getFirestore(admin), tokens = {};
async function call(name, data = {}, user = 'a') {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {method: 'POST',
    headers: {'Content-Type': 'application/json', ...(user ? {Authorization: `Bearer ${tokens[user]}`} : {})}, body: JSON.stringify({data})});
  return {status: r.status, ...await r.json()};
}
const ok = r => { assert.equal(r.status, 200, JSON.stringify(r)); return r.result; };
const answer = (adult, violence, racy, faces = 1) => ({safeSearchAnnotation: {adult, violence, racy}, faceAnnotations: Array(faces).fill({})});
const vision = response => db.doc('serverSecurity/photoTest').set({response});
const own = async (user = 'b') => ok(await call('getPhotoChecks', {}, user)).checks;
const url = (user, name) => `gs://${project}.appspot.com/users/${user}/${name}.jpg`;
const save = (user, name, bytes) => getStorage(admin).bucket().file(`users/${user}/${name}.jpg`).save(bytes, {metadata: {contentType: 'image/jpeg'}});
const card = async () => ok(await call('getAnonymousProfiles')).profiles.find(p => p.uid === 'b');
const look = extra => call('getDiscoveryPhoto', {uid: 'b', ...extra});
// Different drawings for different seeds, detailed enough to be recognised.
const draw = (seed, width = 600, quality = 85) => sharp(Buffer.from(`<svg viewBox="0 0 6 8" width="${width}" height="${width * 4 / 3}">${
  Array.from({length: 48}, (_, i) => `<rect x="${i % 6}" y="${Math.floor(i / 6)}" width="1.01" height="1.01" fill="hsl(0,0%,${(i * i * seed + i * 37) % 100}%)"/>`).join('')}</svg>`))
  .jpeg({quality}).toBuffer();
async function until(check) {
  for (let i = 0; i < 60; i++) { if (await check()) return; await new Promise(r => setTimeout(r, 250)); }
  assert.fail('Did not happen in time');
}
const report = (reason, from = 'a') => db.collection('reports').add({reporterUid: from, reportedUid: 'b', reason, status: 'pending', createdAt: Timestamp.now()});
const seen = () => db.doc('photoGuesses/a_b').set({viewerUid: 'a', targetUid: 'b', missed: [], open: true, first: true});
before(async () => {
  for (const user of ['a', 'b']) {
    try { await getAuth(admin).createUser({uid: user, email: `${user}@test.invalid`, password: 'EmulatorPass123!'}); }
    catch (e) { if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(e.code)) throw e; }
    tokens[user] = (await (await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
      {method: 'POST', headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({email: `${user}@test.invalid`, password: 'EmulatorPass123!', returnSecureToken: true})})).json()).idToken;
  }
});
beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`, {method: 'DELETE'});
  const birthDate = Timestamp.fromDate(new Date(Date.UTC(1995, 0, 1)));
  await save('b', '1', await draw(7)); await save('b', '2', await draw(11));
  await db.doc('profiles/a').set({uid: 'a', gender: 'man', birthDate});
  await db.doc('profiles/b').set({uid: 'b', gender: 'woman', birthDate, photoUrls: [url('b', '1'), url('b', '2')]});
  for (const id of ['a', 'b']) await db.doc(`publicProfiles/${id}`).set({uid: id, age: 30, discoveryEnabled: true, datePreferences: ['coffee']});
  await db.doc('preferences/b').set({uid: 'b', photoInDiscovery: true});
});
after(() => deleteApp(admin));

test('levels decide; a missing or unknown level never passes', () => {
  const status = (...a) => judge(answer(...a)).status;
  assert.equal(status('UNLIKELY', 'UNLIKELY', 'LIKELY'), 'ok');
  assert.equal(status('UNLIKELY', 'UNLIKELY', 'UNLIKELY', 0), 'noFace');
  assert.equal(status('LIKELY', 'UNLIKELY', 'UNLIKELY'), 'rejected');
  assert.equal(status('UNLIKELY', 'VERY_LIKELY', 'UNLIKELY'), 'rejected');
  assert.equal(status('UNLIKELY', 'UNLIKELY', 'VERY_LIKELY'), 'review');
  assert.equal(status('POSSIBLE', 'UNLIKELY', 'LIKELY'), 'review');
  for (const bad of [undefined, {}, {error: {code: 3}}, answer('UNKNOWN', 'UNLIKELY', 'UNLIKELY'), answer('UNLIKELY', undefined, 'UNLIKELY')])
    assert.throws(() => judge(bad));
});
test('a card offers its photo only once it is approved', async () => {
  assert.ok(!('photo' in await card()));
  assert.deepEqual(await own(), ['ok', 'ok']);
  assert.equal((await card()).photo, true);
  assert.equal(ok(await look()).level, 'frosted');
});
test('an unsafe photo reaches nobody, and no guess is spent on it', async () => {
  await vision(answer('VERY_LIKELY', 'UNLIKELY', 'VERY_LIKELY'));
  assert.equal((await look({question: 'firstDate', option: 'coffee'})).status, 403);
  assert.equal((await db.collection('photoGuesses').get()).size, 0);
  assert.deepEqual(await own(), ['rejected', 'rejected']);
  assert.ok(!('photo' in await card()));
});
test('without a verdict the photo stays closed and is tried again', async () => {
  await vision('down');
  assert.deepEqual(await own(), ['pending', 'pending']);
  assert.equal((await look()).status, 403);
  await vision(null);
  assert.deepEqual(await own(), ['ok', 'ok']);
});
test('a file that is no picture is refused for good', async () => {
  await save('b', '1', Buffer.from('not a picture'));
  assert.deepEqual(await own(), ['rejected', 'ok']);
  assert.equal((await look()).status, 403);
  await own();
  assert.equal((await db.doc('photoLimits/b').get()).data().count, 2);
});
test('a verdict holds for its exact file and costs one check', async () => {
  await own(); await own();
  assert.equal((await db.doc('photoLimits/b').get()).data().count, 2);
  await vision(answer('VERY_LIKELY', 'UNLIKELY', 'UNLIKELY'));
  await save('b', '1', await draw(13));
  assert.equal((await look()).status, 403);
  assert.deepEqual(await own(), ['rejected', 'ok']);
});
test('a photo without a face waits for the mutual reveal', async () => {
  await vision(answer('UNLIKELY', 'UNLIKELY', 'UNLIKELY', 0));
  assert.deepEqual(await own(), ['noFace', 'noFace']);
  assert.ok(!('photo' in await card()));
  assert.equal((await look()).status, 403);
  await db.doc('discoverySessions/a_b').set({userAUid: 'a', userBUid: 'b', status: 'revealed'});
  assert.ok(ok(await call('getRevealedPhoto', {sessionId: 'a_b', index: 0})).bytes);
});
test('the same face picture under another account waits for a person', async () => {
  await own();
  await db.doc('profiles/a').update({photoUrls: [url('a', '1'), url('a', '2')]});
  // Smaller and recompressed, as a copied photo would be.
  await save('a', '1', await draw(7, 400, 60)); await save('a', '2', await draw(29));
  assert.deepEqual(await own('a'), ['review', 'ok']);
  assert.deepEqual(await own(), ['ok', 'ok']);
  const [item] = await waiting(db);
  assert.deepEqual([item.uid, item.reason], ['a', 'duplicate']);
  await decide(db, item.id, 'approve');
  assert.deepEqual(await own('a'), ['ok', 'ok']);
});
test('a report hides photos only when the reporter has seen them', async () => {
  await own();
  await report('inappropriatePhoto');
  await new Promise(r => setTimeout(r, 3000));
  assert.deepEqual(await own(), ['ok', 'ok']);
  await seen();
  await report('spam'); await report('fakeProfile');
  await until(async () => (await own())[0] === 'review');
  // A guess opened only the first one.
  assert.deepEqual(await own(), ['review', 'ok']);
  assert.ok(!('photo' in await card()));
  assert.equal((await look()).status, 403);
});
test('after a mutual reveal a held photo is left out; the rest still open', async () => {
  await own();
  await db.doc('discoverySessions/a_b').set({userAUid: 'a', userBUid: 'b', status: 'revealed'});
  await db.doc((await db.collection('photoChecks').where('path', '==', 'users/b/1.jpg').get()).docs[0].ref.path).update({status: 'review'});
  assert.equal(ok(await call('getRevealedPhoto', {sessionId: 'a_b', index: 0})).bytes, null);
  assert.ok(ok(await call('getRevealedPhoto', {sessionId: 'a_b', index: 1})).bytes);
});
test('a held photo cannot come back as a new upload; a cleared one stays open', async () => {
  await own(); await seen(); await report('inappropriatePhoto');
  await until(async () => (await own())[0] === 'review');
  await save('b', '3', await draw(7, 500, 70));
  await db.doc('profiles/b').update({photoUrls: [url('b', '3')]});
  assert.deepEqual(await own(), ['review']);
  await db.doc('profiles/b').update({photoUrls: [url('b', '1')]});
  await decide(db, (await waiting(db)).find(x => x.path === 'users/b/1.jpg').id, 'approve');
  await report('inappropriatePhoto');
  await new Promise(r => setTimeout(r, 3000));
  assert.deepEqual(await own(), ['ok']);
});
test('a day has a bounded number of checks', async () => {
  await db.doc('photoLimits/b').set({day: new Date().toISOString().slice(0, 10), count: 39});
  assert.deepEqual(await own(), ['ok', 'pending']);
});
test('verdicts are the server’s alone', async () => {
  await own();
  assert.equal((await call('getPhotoChecks', {}, null)).status, 401);
  assert.equal((await call('getPhotoChecks', {uid: 'a'})).status, 400);
  const id = (await db.collection('photoChecks').get()).docs[0].id;
  for (const [method, path] of [['GET', `photoChecks/${id}`], ['PATCH', `photoChecks/${id}`], ['PATCH', 'photoLimits/b']]) {
    const r = await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${project}/databases/(default)/documents/${path}`, {method,
      headers: {Authorization: `Bearer ${tokens.b}`, 'Content-Type': 'application/json'}, ...(method === 'PATCH' ? {body: '{"fields":{}}'} : {})});
    assert.equal(r.status, 403);
  }
});
