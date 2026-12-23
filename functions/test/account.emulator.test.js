'use strict';
const {test, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {getStorage} = require('firebase-admin/storage');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST)
  throw Error('Demo Auth/Firestore/Functions/Storage emulators required');
const app = initializeApp({projectId: project, storageBucket: `${project}.appspot.com`});
const db = getFirestore(app), auth = getAuth(app), bucket = getStorage(app).bucket(), tokens = {};

async function call(name, user, data = {}) {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {
    method: 'POST', headers: {'Content-Type': 'application/json',
      ...(user ? {Authorization: `Bearer ${tokens[user] ?? user}`} : {})},
    body: JSON.stringify({data})});
  return {status: r.status, ...await r.json()};
}
function ok(r) { assert.equal(r.status, 200, JSON.stringify(r)); return r.result; }
const exists = async path => (await db.doc(path).get()).exists;

beforeEach(async () => {
  const r = await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`, {method: 'DELETE'});
  assert.equal(r.status, 200);
  for (const uid of ['a', 'ab', 'b']) {
    try { await auth.createUser({uid, email: `${uid}@test.invalid`, password: 'EmulatorPass123!'}); }
    catch (e) { if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(e.code)) throw e; }
    const s = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`, {
      method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({email: `${uid}@test.invalid`, password: 'EmulatorPass123!', returnSecureToken: true})});
    tokens[uid] = (await s.json()).idToken;
    for (const name of ['users', 'profiles', 'publicProfiles', 'preferences']) await db.doc(`${name}/${uid}`).set({uid});
    await bucket.file(`users/${uid}/photos/1.jpg`).save(Buffer.from('x'), {metadata: {contentType: 'image/jpeg'}});
  }
  for (const id of ['a_b', 'ab_b']) {
    const [userAUid, userBUid] = id.split('_'), pair = {userAUid, userBUid};
    await db.doc(`matches/${id}`).set({...pair, status: 'active'});
    await db.doc(`conversations/${id}`).set({...pair, matchId: id});
    await db.doc(`conversations/${id}/messages/m`).set({text: 'x'});
    await db.doc(`discoverySessions/${id}`).set({...pair, status: 'revealed', updatedAt: Timestamp.now()});
    await db.doc(`discoverySessions/${id}/answers/q`).set({text: 'x'});
    await db.doc(`discoverySessions/${id}/serverPrivate/reveal`).set({userAWantsReveal: true});
    await db.doc(`discoveryConversations/discovery_${id}`).set({...pair, sessionId: id});
    await db.doc(`discoveryConversations/discovery_${id}/messages/m`).set({text: 'x'});
    await db.doc(`interactions/${userAUid}_b`).set({fromUid: userAUid, toUid: 'b', type: 'specialInterest', specialInterestReason: 'humor'});
    await db.doc(`interactions/b_${userAUid}`).set({fromUid: 'b', toUid: userAUid, type: 'like'});
    await db.doc(`blocks/${userAUid}_x`).set({blockerUid: userAUid, blockedUid: 'x'});
    await db.doc(`reports/${id}`).set({reporterUid: 'b', reportedUid: userAUid});
  }
});
after(() => deleteApp(app));

test('deleteAccount erases every trace of one member and nobody else', async () => {
  assert.deepEqual(ok(await call('deleteAccount', 'a')), {deleted: true});
  for (const path of ['users/a', 'profiles/a', 'publicProfiles/a', 'preferences/a', 'matches/a_b',
    'conversations/a_b', 'conversations/a_b/messages/m', 'discoverySessions/a_b', 'discoverySessions/a_b/answers/q',
    'discoverySessions/a_b/serverPrivate/reveal', 'discoveryConversations/discovery_a_b',
    'discoveryConversations/discovery_a_b/messages/m', 'interactions/a_b', 'interactions/b_a', 'blocks/a_x'])
    assert.equal(await exists(path), false, path);
  await assert.rejects(auth.getUser('a'), e => e.code === 'auth/user-not-found');
  assert.equal((await bucket.file('users/a/photos/1.jpg').exists())[0], false);
  // `ab` shares a prefix with `a`; it and the partner must be untouched.
  for (const path of ['users/ab', 'profiles/b', 'publicProfiles/ab', 'matches/ab_b', 'conversations/ab_b/messages/m',
    'discoverySessions/ab_b/answers/q', 'discoveryConversations/discovery_ab_b/messages/m', 'interactions/ab_b', 'blocks/ab_x'])
    assert.equal(await exists(path), true, path);
  assert.equal((await bucket.file('users/ab/photos/1.jpg').exists())[0], true);
  assert.equal((await auth.getUser('b')).uid, 'b');
  assert.equal(await exists('reports/a_b'), true);
});

test('deleteAccount needs a signed-in caller, no arguments and a recent login', async () => {
  assert.equal((await call('deleteAccount', null)).status, 401);
  assert.equal((await call('deleteAccount', 'a', {uid: 'b'})).status, 400);
  // Emulator tokens are unsigned, so an old sign-in time can be forged here.
  const [head, body] = tokens.a.split('.');
  const claims = {...JSON.parse(Buffer.from(body, 'base64url')), auth_time: Math.floor(Date.now() / 1000) - 3600};
  const stale = `${head}.${Buffer.from(JSON.stringify(claims)).toString('base64url')}.`;
  const refused = await call('deleteAccount', stale);
  assert.equal(refused.status, 400); assert.equal(refused.error.message, 'recent-login-required');
  assert.equal(await exists('profiles/a'), true); assert.equal((await auth.getUser('a')).uid, 'a');
});

test('endMatch closes the match and session for both and is repeatable', async () => {
  for (let i = 0; i < 2; i++) assert.deepEqual(ok(await call('endMatch', 'b', {otherUid: 'a'})), {ended: true});
  assert.equal((await db.doc('matches/a_b').get()).data().status, 'ended');
  assert.equal((await db.doc('discoverySessions/a_b').get()).data().status, 'closed');
  const own = (await db.doc('interactions/b_a').get()).data();
  assert.equal(own.type, 'pass');
  assert.equal((await db.doc('interactions/a_b').get()).data().type, 'specialInterest');
  assert.equal((await db.doc('matches/ab_b').get()).data().status, 'active');
});

test('endMatch refuses strangers, forged input and missing matches', async () => {
  assert.equal((await call('endMatch', null, {otherUid: 'a'})).status, 401);
  for (const data of [{}, {otherUid: 'b'}, {otherUid: 'a/b'}, {otherUid: 'a', userAUid: 'x'}])
    assert.equal((await call('endMatch', 'b', data)).status, 400);
  assert.equal((await call('endMatch', 'a', {otherUid: 'ab'})).status, 403);
});

test('the block audit reports first, then canonicalizes and opens the gate', async () => {
  const {audit} = require('../scripts/audit-blocks');
  await db.doc('blocks/random').set({blockerUid: 'b', blockedUid: 'a', createdAt: Timestamp.now()});
  const report = await audit(db, false);
  assert.deepEqual([report.moved, report.ready, await exists('blocks/random')], [1, false, true]);
  assert.equal(await exists('serverSecurity/normalChat'), false);
  await db.doc('blocks/broken').set({blockerUid: 'b'});
  assert.deepEqual([(await audit(db, true)).invalid, await exists('serverSecurity/normalChat')], [['broken'], false]);
  await db.doc('blocks/broken').delete();
  assert.equal((await audit(db, true)).ready, true);
  assert.equal(await exists('blocks/b_a'), true); assert.equal(await exists('blocks/random'), false);
  assert.equal((await db.doc('serverSecurity/normalChat').get()).data().canonicalBlocksReady, true);
});
