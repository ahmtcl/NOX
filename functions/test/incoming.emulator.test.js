'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const wipe = require('./wipe');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST) throw Error('Demo Auth/Functions/Firestore emulators required');
const admin = initializeApp({projectId: project}), db = getFirestore(admin);
const base = Date.now() - 1e6;
let token;
async function call(name, data = {}, auth = token) {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {method: 'POST',
    headers: {'Content-Type': 'application/json', ...(auth ? {Authorization: `Bearer ${auth}`} : {})},
    body: JSON.stringify({data})});
  return {status: r.status, ...await r.json()};
}
const documents = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${project}/databases/(default)/documents`;
const plan = (name, ms = 3600000) => db.doc('memberships/a').set({plan: name, expiresAt: Timestamp.fromMillis(Date.now() + ms)});
const like = (from, at, type = 'like', extra = {}) => db.doc(`interactions/${from}_a`).set(
  {fromUid: from, toUid: 'a', type, createdAt: Timestamp.fromMillis(base + at), updatedAt: Timestamp.now(), ...extra});
const names = r => r.result.items.map(i => i.fromUid);
before(async () => {
  try { await getAuth(admin).createUser({uid: 'a', email: 'a@test.invalid', password: 'EmulatorPass123!'}); }
  catch (e) { if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(e.code)) throw e; }
  const r = await (await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
    {method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({email: 'a@test.invalid', password: 'EmulatorPass123!', returnSecureToken: true})})).json();
  token = r.idToken;
});
beforeEach(async () => {
  await wipe();
  await db.doc('profiles/a').set({uid: 'a', birthDate: Timestamp.fromDate(new Date(Date.UTC(1995, 0, 1)))});
  await like('old', 1);
  await like('star', 2, 'specialInterest', {specialInterestReason: 'humor'});
  await like('new', 3);
  // None of these wait for an answer.
  await like('answered', 4); await db.doc('interactions/a_answered').set({fromUid: 'a', toUid: 'answered', type: 'pass'});
  await like('blocked', 5); await db.doc('blocks/a_blocked').set({blockerUid: 'a', blockedUid: 'blocked'});
  await like('blocker', 6); await db.doc('blocks/blocker_a').set({blockerUid: 'blocker', blockedUid: 'a'});
  await like('passed', 7, 'pass');
});
after(() => deleteApp(admin));

test('everyone gets the numbers, only a running Deluxe plan gets the people', async () => {
  const refused = async () => {
    const r = await call('getIncomingInterests');
    assert.equal(r.status, 403);
    assert.equal(r.error.details.reason, 'premiumRequired');
    assert.equal(JSON.stringify(r).includes('star'), false);
  };
  assert.deepEqual((await call('getIncomingSummary')).result, {likes: 2, specialInterests: 1});
  await refused();
  await plan('basic'); await refused();
  await plan('deluxe', -1000); await refused();
  await plan('deluxe');
  assert.deepEqual((await call('getIncomingInterests')).result, {items: [{fromUid: 'new', type: 'like'},
    {fromUid: 'star', type: 'specialInterest', reason: 'humor'}, {fromUid: 'old', type: 'like'}], nextCursor: null});
});

test('the app cannot read who is interested around the server, not even with Deluxe', async () => {
  await plan('deluxe');
  const headers = {Authorization: `Bearer ${token}`, 'Content-Type': 'application/json'};
  assert.equal((await fetch(`${documents}/interactions/new_a`, {headers})).status, 403);
  const where = field => ({structuredQuery: {from: [{collectionId: 'interactions'}],
    where: {fieldFilter: {field: {fieldPath: field}, op: 'EQUAL', value: {stringValue: 'a'}}}}});
  const query = body => fetch(`${documents}:runQuery`, {method: 'POST', headers, body: JSON.stringify(body)});
  assert.equal((await query(where('toUid'))).status, 403);
  // Their own answers stay readable.
  assert.equal((await fetch(`${documents}/interactions/a_answered`, {headers})).status, 200);
  assert.equal((await query(where('fromUid'))).status, 200);
});

test('pages follow each other, past answered people and a vanished row', async () => {
  await plan('deluxe');
  const first = await call('getIncomingInterests', {limit: 1});
  assert.deepEqual(names(first), ['new']);
  await db.doc('interactions/new_a').delete();
  const second = await call('getIncomingInterests', {limit: 1, cursor: first.result.nextCursor});
  assert.deepEqual(names(second), ['star']);
  const third = await call('getIncomingInterests', {limit: 1, cursor: second.result.nextCursor});
  assert.deepEqual(names(third), ['old']);
  const last = await call('getIncomingInterests', {limit: 1, cursor: third.result.nextCursor});
  assert.deepEqual(last.result, {items: [], nextCursor: null});
});

test('more than a hundred are still counted', async () => {
  const batch = db.batch();
  for (let i = 0; i < 110; i++) batch.set(db.doc(`interactions/p${i}_a`), {fromUid: `p${i}`, toUid: 'a',
    type: i % 2 ? 'like' : 'specialInterest', createdAt: Timestamp.fromMillis(base + 100 + i)});
  await batch.commit();
  const {likes, specialInterests} = (await call('getIncomingSummary')).result;
  assert.equal(specialInterests, 56);
  // Answered and blocked ones that old are counted too.
  assert.equal(likes, 60);
});

test('strangers and malformed pages are refused', async () => {
  assert.equal((await call('getIncomingInterests', {}, null)).status, 401);
  assert.equal((await call('getIncomingSummary', {}, null)).status, 401);
  await plan('deluxe');
  for (const bad of [{limit: 0}, {limit: 31}, {limit: '5'}, {cursor: 'x'}, {cursor: 5}, {cursor: '1.1.a/b'}, {uid: 'b'}])
    assert.equal((await call('getIncomingInterests', bad)).status, 400, JSON.stringify(bad));
  assert.equal((await call('getIncomingSummary', {uid: 'b'})).status, 400);
});
