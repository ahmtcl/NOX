'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {getStorage} = require('firebase-admin/storage');
const sharp = require('sharp');
const {setAdmin} = require('../scripts/set-admin');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST) throw Error('Demo emulators required');
const admin = initializeApp({projectId: project, storageBucket: `${project}.appspot.com`}), db = getFirestore(admin), auth = getAuth(admin), tokens = {};
async function call(name, data = {}, user = 'b') {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {method: 'POST',
    headers: {'Content-Type': 'application/json', ...(user ? {Authorization: `Bearer ${tokens[user]}`} : {})}, body: JSON.stringify({data})});
  return {status: r.status, ...await r.json()};
}
const ok = r => { assert.equal(r.status, 200, JSON.stringify(r)); return r.result; };
const refused = (r, reason) => assert.equal(r.error?.details?.reason, reason, JSON.stringify(r));
const bucket = getStorage(admin).bucket(), url = name => `gs://${project}.appspot.com/users/b/${name}.jpg`;
const save = (name, bytes) => bucket.file(`users/b/${name}.jpg`).save(bytes, {metadata: {contentType: 'image/jpeg'}});
const draw = seed => sharp(Buffer.from(`<svg viewBox="0 0 6 8" width="300" height="400">${
  Array.from({length: 48}, (_, i) => `<rect x="${i % 6}" y="${Math.floor(i / 6)}" width="1.01" height="1.01" fill="hsl(0,0%,${(i * i * seed + i * 37) % 100}%)"/>`).join('')}</svg>`)).jpeg().toBuffer();
const vision = (faces, adult = 'UNLIKELY') => db.doc('serverSecurity/photoTest').set({response: faces === 'down' ? faces : {safeSearchAnnotation: {adult, violence: 'UNLIKELY', racy: 'UNLIKELY'}, faceAnnotations: Array(faces).fill({})}});
const send = async (seed = 99) => call('submitVerification', {selfie: (await draw(seed)).toString('base64')});
const status = async () => ok(await call('getVerification')).status;
const look = async () => ok(await call('getVerificationReview', {uid: 'b'}, 'boss'));
const selfieExists = async () => (await bucket.file('verifications/b.jpg').exists())[0];
const decide = (seen, reason) => call('decideVerification', {uid: 'b', selfie: seen.selfie.sha, photos: seen.photos.map(p => p.sha), ...(reason ? {reason} : {})}, 'boss');
const inDeck = async () => ok(await call('getAnonymousProfiles', {}, 'a')).profiles.find(p => p.uid === 'b').verified === true;
const byId = async () => ok(await call('getAnonymousProfiles', {uids: ['b']}, 'a')).profiles[0].verified === true;
async function verify() {
  ok(await call('startVerification')); ok(await send());
  const seen = await look(); ok(await decide(seen));
  return seen;
}
before(async () => {
  for (const user of ['boss', 'a', 'b']) {
    await auth.deleteUser(user).catch(() => {});
    await auth.createUser({uid: user, email: `${user}@test.invalid`, emailVerified: true, password: 'EmulatorPass123!'});
    tokens[user] = (await (await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
      {method: 'POST', headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({email: `${user}@test.invalid`, password: 'EmulatorPass123!', returnSecureToken: true})})).json()).idToken;
  }
  await setAdmin(auth, 'boss', true);
});
beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`, {method: 'DELETE'});
  await bucket.file('verifications/b.jpg').delete({ignoreNotFound: true});
  const birthDate = Timestamp.fromDate(new Date(Date.UTC(1995, 0, 1)));
  await save('1', await draw(7)); await save('2', await draw(11));
  await db.doc('profiles/a').set({uid: 'a', gender: 'man', birthDate});
  await db.doc('profiles/b').set({uid: 'b', displayName: 'Deniz', age: 30, gender: 'woman', birthDate, photoUrls: [url('1'), url('2')]});
  for (const id of ['a', 'b']) await db.doc(`publicProfiles/${id}`).set({uid: id, age: 30, discoveryEnabled: true});
});
after(() => deleteApp(admin));

test('a compared selfie gives the mark everywhere, and the selfie is deleted', async () => {
  assert.equal(await status(), 'none');
  const {pose} = ok(await call('startVerification'));
  assert.ok(pose.fingers >= 1 && pose.fingers <= 5 && ['cheek', 'chin', 'head'].includes(pose.place));
  ok(await send());
  assert.equal(await status(), 'waiting');
  assert.deepEqual([await inDeck(), await byId(), await selfieExists()], [false, false, true]);
  assert.deepEqual(ok(await call('getVerificationReviews', {}, 'boss')), {total: 1, items: [{uid: 'b', pose, name: 'Deniz', age: 30}]});
  const seen = await look();
  assert.equal(seen.photos.length, 2);
  ok(await decide(seen));
  assert.equal(await status(), 'verified');
  assert.deepEqual([await inDeck(), await byId(), await selfieExists()], [true, true, false]);
  await db.doc('discoverySessions/a_b').set({userAUid: 'a', userBUid: 'b', status: 'revealed'});
  assert.equal(ok(await call('getRevealedProfile', {sessionId: 'a_b'}, 'a')).profile.verified, true);
  assert.deepEqual(await look(), {selfie: null, photos: []});
  refused(await call('startVerification'), 'verified');
});
test('another first photo has no mark; a compared one keeps it', async () => {
  await verify();
  await db.doc('profiles/b').update({photoUrls: [url('2')]});
  assert.equal(await inDeck(), true);
  await save('3', await draw(29));
  await db.doc('profiles/b').update({photoUrls: [url('3'), url('1')]});
  ok(await call('getPhotoChecks'));
  assert.deepEqual([await inDeck(), await byId(), await status()], [false, false, 'changed']);
  ok(await call('startVerification'));
});
test('a file replaced under the same name, or a held photo, loses the mark', async () => {
  await verify();
  const [check] = (await db.collection('photoChecks').where('path', '==', 'users/b/1.jpg').get()).docs;
  await check.ref.update({status: 'review'});
  assert.equal(await inDeck(), false);
  await check.ref.update({status: 'ok'});
  assert.equal(await inDeck(), true);
  await save('1', await draw(31)); ok(await call('getPhotoChecks'));
  assert.equal(await inDeck(), false);
});
test('a decision covers only what was on the screen', async () => {
  ok(await call('startVerification')); ok(await send());
  const seen = await look();
  await save('1', await draw(37));
  ok(await decide(seen)); ok(await call('getPhotoChecks'));
  assert.equal(await status(), 'changed');
  ok(await call('startVerification')); ok(await send(41));
  refused(await decide(seen), 'changed');
  assert.equal(await status(), 'waiting');
});
test('a refusal says why and allows another try', async () => {
  ok(await call('startVerification')); ok(await send());
  refused(await call('startVerification'), 'waiting');
  ok(await decide(await look(), 'pose'));
  assert.deepEqual(ok(await call('getVerification')), {status: 'rejected', reason: 'pose'});
  assert.deepEqual([await inDeck(), await selfieExists()], [false, false]);
  ok(await call('startVerification'));
});
test('a selfie needs a recent pose and exactly one decent face', async () => {
  refused(await send(), 'expired');
  ok(await call('startVerification'));
  for (const bad of [[0], [2], [1, 'VERY_LIKELY']]) { await vision(...bad); refused(await send(), 'face'); }
  await vision('down'); assert.equal((await send()).status, 503);
  await vision(1);
  for (const selfie of ['', 5, Buffer.from('no picture').toString('base64')]) assert.equal((await call('submitVerification', {selfie})).status, 400);
  assert.equal(await selfieExists(), false);
  await db.doc('verifications/b').update({startedAt: Date.now() - 16 * 60e3});
  refused(await send(), 'expired');
});
test('there has to be an approved photo to compare with', async () => {
  await vision(0);
  refused(await call('startVerification'), 'photo');
  await db.doc('profiles/b').update({photoUrls: []});
  refused(await call('startVerification'), 'photo');
});
test('only administrators see selfies or decide; nobody writes a mark', async () => {
  ok(await call('startVerification')); ok(await send());
  const seen = await look(), decision = {uid: 'b', selfie: seen.selfie.sha, photos: [seen.photos[0].sha]};
  for (const [name, data] of [['getVerificationReviews', {}], ['getVerificationReview', {uid: 'b'}], ['decideVerification', decision]]) {
    assert.equal((await call(name, data, 'b')).status, 403);
    assert.equal((await call(name, data, null)).status, 401);
  }
  assert.equal((await call('decideVerification', {...decision, photos: []}, 'boss')).status, 400);
  assert.equal((await call('decideVerification', {...decision, reason: 'mood'}, 'boss')).status, 400);
  for (const method of ['GET', 'PATCH']) {
    const r = await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${project}/databases/(default)/documents/verifications/b`, {method,
      headers: {Authorization: `Bearer ${tokens.b}`, 'Content-Type': 'application/json'}, ...(method === 'PATCH' ? {body: '{"fields":{"status":{"stringValue":"verified"}}}'} : {})});
    assert.equal(r.status, 403);
  }
  const own = await fetch(`http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}/v0/b/${project}.appspot.com/o/${encodeURIComponent('verifications/b.jpg')}?alt=media`, {headers: {Authorization: `Firebase ${tokens.b}`}});
  assert.equal(own.status, 403);
});
test('deleting the account deletes the selfie and the mark', async () => {
  ok(await call('startVerification')); ok(await send());
  ok(await call('deleteAccount'));
  assert.equal(await selfieExists(), false);
  assert.equal((await db.doc('verifications/b').get()).exists, false);
});
