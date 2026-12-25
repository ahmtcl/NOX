'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {getStorage} = require('firebase-admin/storage');
const sharp = require('sharp');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST) throw Error('Demo emulators required');
const admin = initializeApp({projectId: project, storageBucket: `${project}.appspot.com`}), db = getFirestore(admin), tokens = {};
const documents = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${project}/databases/(default)/documents`;
async function call(name, data, user = 'a') {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {method: 'POST',
    headers: {'Content-Type': 'application/json', ...(user ? {Authorization: `Bearer ${tokens[user]}`} : {})}, body: JSON.stringify({data})});
  return {status: r.status, ...await r.json()};
}
const photo = (extra = {}, user) => call('getDiscoveryPhoto', {uid: 'b', ...extra}, user);
const guess = option => photo({question: 'firstDate', option});
const ok = r => { assert.equal(r.status, 200, JSON.stringify(r)); return r.result; };
const picture = r => Buffer.from(r.bytes, 'base64');
// How much detail survives: the mean difference between neighbouring pixels.
async function detail(bytes) {
  const {data, info} = await sharp(bytes).greyscale().resize(300, 400, {fit: 'fill'}).raw().toBuffer({resolveWithObject: true});
  let sum = 0;
  for (let i = 1; i < data.length; i++) if (i % info.width) sum += Math.abs(data[i] - data[i - 1]);
  return sum / data.length;
}
let original;
before(async () => {
  for (const user of ['a', 'b']) {
    try { await getAuth(admin).createUser({uid: user, email: `${user}@test.invalid`, password: 'EmulatorPass123!'}); }
    catch (e) { if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(e.code)) throw e; }
    const r = await (await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
      {method: 'POST', headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({email: `${user}@test.invalid`, password: 'EmulatorPass123!', returnSecureToken: true})})).json();
    tokens[user] = r.idToken;
  }
  const stripes = Array.from({length: 60}, (_, i) => `<rect x="${i * 10}" width="5" height="800"/>`).join('');
  original = await sharp(Buffer.from(`<svg width="600" height="800"><rect width="600" height="800" fill="#fff"/>${stripes}</svg>`))
    .withExif({IFD0: {Copyright: 'gizli-yer'}}).jpeg().toBuffer();
  await getStorage(admin).bucket().file('users/b/photo.jpg').save(original, {metadata: {contentType: 'image/jpeg'}});
});
beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`, {method: 'DELETE'});
  await db.doc('serverSecurity/normalChat').set({canonicalBlocksReady: true});
  const birthDate = Timestamp.fromDate(new Date(Date.UTC(1995, 0, 1)));
  await db.doc('profiles/a').set({uid: 'a', gender: 'man', birthDate});
  await db.doc('profiles/b').set({uid: 'b', gender: 'woman', birthDate, photoUrls: [`gs://${project}.appspot.com/users/b/photo.jpg`]});
  for (const id of ['a', 'b']) await db.doc(`publicProfiles/${id}`).set({uid: id, age: 30, discoveryEnabled: true, datePreferences: ['coffee']});
  await db.doc('preferences/b').set({uid: 'b', photoInDiscovery: true});
});
after(() => deleteApp(admin));

test('a right first guess opens the photo; only the server clears the frost', async () => {
  const frosted = ok(await photo());
  assert.deepEqual([frosted.level, frosted.missed, frosted.first], ['frosted', [], false]);
  assert.equal((await db.collection('photoGuesses').get()).size, 0);
  const clear = ok(await guess('coffee'));
  assert.deepEqual([clear.level, clear.missed, clear.first], ['clear', [], true]);
  assert.ok(await detail(picture(clear)) > 10 * await detail(picture(frosted)));
  for (const r of [frosted, clear]) assert.equal(picture(r).includes('gizli-yer'), false);
  assert.ok(original.includes('gizli-yer'));
  // It stays open, and a later miss takes nothing away.
  assert.equal(ok(await guess('museum')).first, true);
  assert.equal(ok(await photo()).level, 'clear');
});

test('a miss clears half, the same miss again changes nothing, the second opens', async () => {
  const frosted = ok(await photo()), half = ok(await guess('museum'));
  assert.deepEqual([half.level, half.missed, half.first], ['half', ['museum'], false]);
  assert.ok(await detail(picture(half)) > await detail(picture(frosted)));
  assert.equal(ok(await guess('museum')).level, 'half');
  const open = ok(await guess('dinner'));
  assert.deepEqual([open.level, open.missed, open.first], ['clear', ['museum', 'dinner'], false]);
});

test('right on the second guess opens without the first-guess note', async () => {
  ok(await guess('museum'));
  const open = ok(await guess('coffee'));
  assert.deepEqual([open.level, open.first], ['clear', false]);
});

test('nobody skips the guess unless there is nothing to guess', async () => {
  assert.equal((await photo({open: true})).status, 403);
  await db.doc('publicProfiles/b').update({datePreferences: ['removed-option'], personalityTraits: ['calm']});
  assert.equal(ok(await photo({open: true})).level, 'clear');
  assert.equal(ok(await photo()).first, false);
});

test('without consent, visibility or a photo, or with a block, nothing is sent', async () => {
  const closed = async change => {
    await change();
    for (const r of [await photo(), await guess('coffee')]) { assert.equal(r.status, 403); assert.equal(JSON.stringify(r).includes('bytes'), false); }
  };
  const card = async () => ok(await call('getAnonymousProfiles', {})).profiles.find(p => p.uid === 'b');
  // Looking asks for the verdict that a card needs.
  ok(await photo());
  assert.equal((await card()).photo, true);
  await closed(() => db.doc('preferences/b').set({uid: 'b'}));
  assert.equal('photo' in await card(), false);
  await closed(() => db.doc('preferences/b').set({uid: 'b', photoInDiscovery: true, preferredGender: 'woman'}));
  await db.doc('preferences/b').set({uid: 'b', photoInDiscovery: true});
  for (const [id, from, to] of [['a_b', 'a', 'b'], ['b_a', 'b', 'a']]) {
    await closed(() => db.doc(`blocks/${id}`).set({blockerUid: from, blockedUid: to}));
    await db.doc(`blocks/${id}`).delete();
  }
  await closed(() => db.doc('publicProfiles/b').update({discoveryEnabled: false}));
  await db.doc('publicProfiles/b').update({discoveryEnabled: true});
  await closed(() => db.doc('profiles/b').update({photoUrls: []}));
  assert.equal('photo' in await card(), false);
});

test('malformed requests are refused', async () => {
  assert.equal((await photo({}, null)).status, 401);
  for (const extra of [{uid: 'a'}, {uid: 'x/y'}, {question: 'firstDate'}, {option: 'coffee'}, {question: 'toString', option: 'coffee'},
    {question: 'firstDate', option: 'jazz'}, {open: false}, {open: true, question: 'firstDate', option: 'coffee'}, {level: 'clear'}])
    assert.equal((await photo(extra)).status, 400, JSON.stringify(extra));
});

test('guesses cannot be read or written around the server; the choice is the member\'s own', async () => {
  ok(await guess('museum'));
  const headers = user => ({Authorization: `Bearer ${tokens[user]}`, 'Content-Type': 'application/json'});
  for (const user of ['a', 'b']) assert.equal((await fetch(`${documents}/photoGuesses/a_b`, {headers: headers(user)})).status, 403);
  const write = (path, fields, user) => fetch(`${documents}/${path}`, {method: 'PATCH', headers: headers(user), body: JSON.stringify({fields})});
  assert.equal((await write('photoGuesses/a_b', {open: {booleanValue: true}}, 'a')).status, 403);
  const choice = value => ({uid: {stringValue: 'b'}, photoInDiscovery: value});
  assert.equal((await write('preferences/b', choice({booleanValue: false}), 'a')).status, 403);
  assert.equal((await write('preferences/b', choice({stringValue: 'yes'}), 'b')).status, 403);
  assert.equal((await write('preferences/b', choice({booleanValue: false}), 'b')).status, 200);
});

test('the other person hears of a right first guess only, before and after the match', async () => {
  const answer = (from, to, type) => call('submitDiscoveryInteraction', {fromUid: from, toUid: to, type}, from);
  await db.doc('memberships/b').set({plan: 'deluxe', expiresAt: Timestamp.fromMillis(Date.now() + 3600000)});
  ok(await guess('coffee'));
  ok(await answer('a', 'b', 'like'));
  assert.deepEqual(ok(await call('getIncomingInterests', {}, 'b')).items, [{fromUid: 'a', type: 'like', guessedFirst: true}]);
  const r = ok(await answer('b', 'a', 'like'));
  assert.equal(r.guessedFirst, true); assert.equal(r.match.id, 'a_b');
  assert.equal('guessedFirst' in (await db.doc('interactions/b_a').get()).data(), false);
});

test('a miss and a pass are never told', async () => {
  ok(await guess('museum')); ok(await guess('coffee'));
  ok(await call('submitDiscoveryInteraction', {fromUid: 'a', toUid: 'b', type: 'like'}));
  assert.equal('guessedFirst' in (await db.doc('interactions/a_b').get()).data(), false);
  await db.doc('photoGuesses/a_b').update({first: true});
  ok(await call('submitDiscoveryInteraction', {fromUid: 'a', toUid: 'b', type: 'pass'}));
  assert.equal('guessedFirst' in (await db.doc('interactions/a_b').get()).data(), false);
});

test('deleting an account deletes guesses by and about its member', async () => {
  for (const [id, viewerUid, targetUid] of [['a_b', 'a', 'b'], ['b_a', 'b', 'a'], ['c_b', 'c', 'b']])
    await db.doc(`photoGuesses/${id}`).set({viewerUid, targetUid, missed: [], open: true, first: true});
  ok(await call('deleteAccount', {}, 'a'));
  assert.deepEqual((await db.collection('photoGuesses').get()).docs.map(d => d.id), ['c_b']);
});
