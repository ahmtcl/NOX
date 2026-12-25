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
async function call(name, data = {}, user = 'boss') {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {method: 'POST',
    headers: {'Content-Type': 'application/json', ...(user ? {Authorization: `Bearer ${tokens[user]}`} : {})}, body: JSON.stringify({data})});
  return {status: r.status, ...await r.json()};
}
const ok = r => { assert.equal(r.status, 200, JSON.stringify(r)); return r.result; };
const file = name => getStorage(admin).bucket().file(`users/b/${name}.jpg`);
const save = (name, bytes) => file(name).save(bytes, {metadata: {contentType: 'image/jpeg'}});
const draw = seed => sharp(Buffer.from(`<svg viewBox="0 0 6 8" width="300" height="400">${
  Array.from({length: 48}, (_, i) => `<rect x="${i % 6}" y="${Math.floor(i / 6)}" width="1.01" height="1.01" fill="hsl(0,0%,${(i * i * seed + i * 37) % 100}%)"/>`).join('')}</svg>`)).jpeg().toBuffer();
const vision = racy => db.doc('serverSecurity/photoTest').set({response: racy ? {safeSearchAnnotation: {adult: 'UNLIKELY', violence: 'UNLIKELY', racy}, faceAnnotations: [{}]} : null});
const own = async () => ok(await call('getPhotoChecks', {}, 'b')).checks;
const queue = async () => ok(await call('getPhotoReviews'));
const look = async id => ok(await call('getReviewPhoto', {id}));
const decide = (id, sha, decision, user) => call('decidePhoto', {id, sha, decision}, user);
before(async () => {
  for (const user of ['boss', 'b']) {
    await auth.deleteUser(user).catch(() => {});
    await auth.createUser({uid: user, email: `${user}@test.invalid`, emailVerified: user === 'boss', password: 'EmulatorPass123!'});
    tokens[user] = (await (await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
      {method: 'POST', headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({email: `${user}@test.invalid`, password: 'EmulatorPass123!', returnSecureToken: true})})).json()).idToken;
  }
});
beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`, {method: 'DELETE'});
  await setAdmin(auth, 'boss@test.invalid', true);
  await save('1', await draw(7)); await save('2', await draw(11));
  await db.doc('profiles/b').set({uid: 'b', displayName: 'Deniz', age: 30, birthDate: Timestamp.fromDate(new Date(Date.UTC(1995, 0, 1))),
    photoUrls: ['1', '2'].map(name => `gs://${project}.appspot.com/users/b/${name}.jpg`)});
  await vision('VERY_LIKELY');
  assert.deepEqual(await own(), ['review', 'review']);
});
after(() => deleteApp(admin));

test('only an administrator sees or decides, and losing the right works at once', async () => {
  const {items: [{id}]} = await queue(), {sha} = await look(id);
  const each = async (user, status) => {
    for (const r of [await call('getPhotoReviews', {}, user), await call('getReviewPhoto', {id}, user), await decide(id, sha, 'approve', user)])
      assert.equal(r.status, status, JSON.stringify(r));
  };
  await each('b', 403); await each(null, 401);
  await setAdmin(auth, 'boss', false);
  await each('boss', 403);
  assert.deepEqual(await own(), ['review', 'review']);
});
test('an address nobody has verified never becomes administrator; other claims stay', async () => {
  await assert.rejects(setAdmin(auth, 'b@test.invalid', true), /verified/);
  await auth.setCustomUserClaims('boss', {tester: true, admin: true});
  await setAdmin(auth, 'boss', false);
  assert.deepEqual((await auth.getUser('boss')).customClaims, {tester: true});
});
test('the list names the member and the reason but no path, reports first', async () => {
  const second = (await db.collection('photoChecks').where('path', '==', 'users/b/2.jpg').get()).docs[0];
  await second.ref.update({reason: 'reported'});
  const {total, items} = await queue();
  assert.equal(total, 2);
  assert.deepEqual(items[0], {id: second.id, reason: 'reported', name: 'Deniz', age: 30});
  assert.equal(items[1].reason, 'unsure');
});
test('approve shows, reject hides, and both can be taken back', async () => {
  const {items} = await queue();
  const photo = await look(items[0].id);
  assert.ok(Buffer.from(photo.bytes, 'base64').equals((await file('1').download())[0]));
  ok(await decide(items[0].id, photo.sha, 'approve'));
  ok(await decide(items[1].id, (await look(items[1].id)).sha, 'reject'));
  assert.deepEqual(await own(), ['ok', 'rejected']);
  assert.equal((await db.doc(`photoChecks/${items[0].id}`).get()).data().decidedBy, 'boss');
  assert.equal((await queue()).total, 0);
  assert.equal((await decide(items[0].id, photo.sha, 'reject')).status, 400);
  ok(await decide(items[0].id, photo.sha, 'undo'));
  assert.deepEqual(await own(), ['review', 'rejected']);
  assert.equal((await decide(items[0].id, photo.sha, 'undo')).status, 400);
});
test('a decision never lands on a picture nobody looked at', async () => {
  const {items: [{id}]} = await queue(), {sha} = await look(id);
  await save('1', await draw(13));
  await own();
  assert.equal((await decide(id, sha, 'approve')).status, 400);
  assert.equal((await own())[0], 'review');
  // Replaced by a harmless one, it no longer waits.
  await vision(null); await save('1', await draw(29));
  assert.deepEqual(await look(id), {bytes: null, sha: null});
  assert.equal((await own())[0], 'ok');
});
test('a deleted photo leaves the list', async () => {
  const {items: [{id}]} = await queue();
  await file('1').delete();
  assert.deepEqual(await look(id), {bytes: null, sha: null});
  assert.equal((await queue()).total, 1);
});
test('malformed requests are refused', async () => {
  const id = 'a'.repeat(64);
  for (const r of [await call('getPhotoReviews', {uid: 'b'}), await call('getReviewPhoto', {id: '../x'}), await decide(id, id, 'delete'), await decide(id, undefined, 'approve')])
    assert.equal(r.status, 400);
  assert.equal((await decide(id, id, 'approve')).status, 404);
});
