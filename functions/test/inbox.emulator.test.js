'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const wipe = require('./wipe');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST) throw Error('Demo emulators required');
const admin = initializeApp({projectId: project, storageBucket: `${project}.appspot.com`}), db = getFirestore(admin), auth = getAuth(admin), tokens = {};
const store = `http://${process.env.FIRESTORE_EMULATOR_HOST}`, base = `projects/${project}/databases/(default)/documents`;
const post = (url, body, user) => fetch(url, {method: 'POST',
  headers: {'Content-Type': 'application/json', ...(user ? {Authorization: `Bearer ${tokens[user]}`} : {})}, body: JSON.stringify(body)});
async function call(name, data = {}, user = 'a') {
  const r = await post(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {data}, user);
  return {status: r.status, ...await r.json()};
}
const ok = r => { assert.equal(r.status, 200, JSON.stringify(r)); return r.result; };
// What the app itself may read and write, through the rules.
const read = async (path, user) => (await fetch(`${store}/v1/${base}/${path}`, {headers: {Authorization: `Bearer ${tokens[user]}`}})).status;
// A message goes together with its count; each one here starts a new minute.
const counted = async (path, user) => {
  const [, conversation, , id] = path.split('/');
  await db.doc(`messageRates/${user}`).delete();
  return [{update: {name: `${base}/messageRates/${user}`, fields: {count: {integerValue: '1'}, message: {stringValue: `${conversation}/${id}`}}},
    updateTransforms: [{fieldPath: 'since', setToServerValue: 'REQUEST_TIME'}]}];
};
const write = async (path, fields, user) => (await post(`${store}/v1/${base}:commit`, {writes: [...(path.includes('/messages/') ? await counted(path, user) : []), {
  update: {name: `${base}/${path}`, fields: Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, {stringValue: v}]))},
  updateTransforms: ['createdAt', ...(path.startsWith('conversations') ? ['updatedAt'] : [])].map(fieldPath => ({fieldPath, setToServerValue: 'REQUEST_TIME'})),
  currentDocument: {exists: false}}]}, user)).status;
const people = ['a', 'b', 'c'];
async function signUp(uid, email = `${uid}@test.invalid`) {
  await auth.deleteUser(uid).catch(() => {});
  await auth.createUser({uid, email, emailVerified: true, password: 'EmulatorPass123!'});
  tokens[uid] = (await (await post(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
    {email, password: 'EmulatorPass123!', returnSecureToken: true})).json()).idToken;
}
const person = async (uid, name) => {
  await db.doc(`profiles/${uid}`).set({uid, displayName: name, age: 30, birthDate: Timestamp.fromDate(new Date(Date.UTC(1995, 0, 1))), bio: `${name} bio`});
  await db.doc(`publicProfiles/${uid}`).set({uid, age: 30, discoveryEnabled: true});
};
before(async () => {
  for (const uid of people) await signUp(uid);
  // The first run of each trigger takes long; do not let it blur the counts.
  const at = Timestamp.now();
  await db.doc('discoverySessions/w_x').set({userAUid: 'w', userBUid: 'x', status: 'questions', questionIds: ['q1', 'q2', 'q3'], currentQuestionIndex: 0, updatedAt: at});
  await db.doc('discoverySessions/w_x/answers/q1_w').set({userUid: 'w'});
  const warm = (check, ms = 60000) => new Promise((done, fail) => { const until = Date.now() + ms;
    const look = async () => await check() ? done() : Date.now() > until ? fail(Error('Triggers did not start')) : setTimeout(look, 300); look(); });
  const box = async () => (await db.doc('inbox/x/chats/w_x').get()).data();
  await warm(async () => (await box())?.unread === 2);
  await db.doc('discoverySessions/w_x').update({status: 'hiddenChat'});
  await db.doc('discoveryConversations/discovery_w_x/messages/m').set({senderUid: 'w', text: 'selam', createdAt: at});
  await warm(async () => (await box())?.unread === 4);
  await db.doc('blocks/w_x').set({blockerUid: 'w', blockedUid: 'x'});
  await warm(async () => !await box());
});
beforeEach(async () => {
  await sleep(500); // Late triggers belong to the test before.
  await wipe();
  await person('a', 'Ada'); await person('b', 'Burak'); await person('c', 'Can');
  const at = Timestamp.now(), pair = {userAUid: 'a', userBUid: 'b', createdAt: at, updatedAt: at};
  await db.doc('serverSecurity/normalChat').set({canonicalBlocksReady: true});
  await db.doc('interactions/a_b').set({fromUid: 'a', toUid: 'b', type: 'like', createdAt: at});
  await db.doc('interactions/b_a').set({fromUid: 'b', toUid: 'a', type: 'like', createdAt: at});
  await db.doc('matches/a_b').set({...pair, status: 'active'});
  await db.doc('discoverySessions/a_b').set({...pair, status: 'questions', questionIds: ['q1', 'q2', 'q3'], currentQuestionIndex: 0, userAWantsReveal: false, userBWantsReveal: false});
});
after(() => deleteApp(admin));

const sleep = ms => new Promise(done => setTimeout(done, ms));
const entry = async (user, id = 'a_b') => (await db.doc(`inbox/${user}/chats/${id}`).get()).data();
const short = e => e && [e.status, e.index, e.turn, e.opened, e.text, e.mine, e.unread];
/** The triggers run on their own; waits until both members see what is expected. */
async function settles(a, b) {
  let now;
  for (let i = 0; i < 100; i++) {
    now = [short(await entry('a')), short(await entry('b'))];
    if (JSON.stringify(now) === JSON.stringify([a, b].map(x => x ?? undefined))) return;
    await sleep(200);
  }
  assert.deepEqual(now, [a ?? undefined, b ?? undefined]);
}
const answer = (q, user) => write(`discoverySessions/a_b/answers/${q}_${user}`, {sessionId: 'a_b', questionId: q, userUid: user, text: 'cevap'}, user);
const chat = async () => {
  await db.doc('discoverySessions/a_b').update({status: 'hiddenChat', currentQuestionIndex: 2});
  const at = Timestamp.now();
  await db.doc('discoveryConversations/discovery_a_b').set({sessionId: 'a_b', userAUid: 'a', userBUid: 'b', createdAt: at, updatedAt: at});
  await settles(['hiddenChat', 2, true, false, null, false, 2], ['hiddenChat', 2, true, false, null, false, 2]);
};
const say = (id, user, text = 'selam') => write(`discoveryConversations/discovery_a_b/messages/${id}`, {id, conversationId: 'discovery_a_b', senderUid: user, text}, user);
const patch = async (path, fields, user) => (await fetch(`${store}/v1/${base}/${path}?${Object.keys(fields).map(k => `updateMask.fieldPaths=${k}`).join('&')}`, {method: 'PATCH',
  headers: {'Content-Type': 'application/json', Authorization: `Bearer ${tokens[user]}`},
  body: JSON.stringify({fields: Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, typeof v === 'number' ? {integerValue: `${v}`} : typeof v === 'boolean' ? {booleanValue: v} : {stringValue: v}]))})})).status;
const seen = user => patch(`inbox/${user}/chats/a_b`, {unread: 0}, user);

test('the questions say whose turn it is', async () => {
  await settles(['questions', 0, true, false, null, false, 1], ['questions', 0, true, false, null, false, 1]);
  assert.equal(await answer('q1', 'a'), 200);
  await settles(['questions', 0, false, false, null, false, 0], ['questions', 0, true, false, null, false, 2]);
  assert.equal(await seen('b'), 200);
  assert.equal(await answer('q1', 'b'), 200);
  await settles(['questions', 0, true, true, null, false, 1], ['questions', 0, true, true, null, false, 0]);
  await db.doc('discoverySessions/a_b').update({currentQuestionIndex: 1});
  await settles(['questions', 1, true, false, null, false, 2], ['questions', 1, true, false, null, false, 1]);
});
test('a message counts for the other one, until they look or answer', async () => {
  await chat();
  await say('m1', 'a', 'Merhaba'); await settles(['hiddenChat', 2, false, false, 'Merhaba', true, 0], ['hiddenChat', 2, true, false, 'Merhaba', false, 3]);
  assert.equal(await seen('b'), 200);
  await say('m2', 'a', 'x'.repeat(500));
  await settles(['hiddenChat', 2, false, false, 'x'.repeat(140), true, 0], ['hiddenChat', 2, true, false, 'x'.repeat(140), false, 1]);
  await say('m3', 'b', 'Selam'); await settles(['hiddenChat', 2, true, false, 'Selam', false, 1], ['hiddenChat', 2, false, false, 'Selam', true, 0]);
  const at = (await db.doc('discoveryConversations/discovery_a_b/messages/m3').get()).data().createdAt;
  assert.ok((await entry('a')).at.toMillis() >= at.toMillis());
});
test('only the owner reads it, and may only say it was seen', async () => {
  await settles(['questions', 0, true, false, null, false, 1], ['questions', 0, true, false, null, false, 1]);
  assert.equal(await read('inbox/a/chats/a_b', 'a'), 200);
  assert.equal(await read('inbox/a/chats/a_b', 'b'), 403);
  assert.equal(await patch('inbox/a/chats/a_b', {unread: 0}, 'b'), 403);
  assert.equal(await patch('inbox/a/chats/a_b', {unread: 5}, 'a'), 403);
  assert.equal(await patch('inbox/a/chats/a_b', {unread: 0, turn: false}, 'a'), 403);
  assert.equal(await patch('inbox/a/chats/a_c', {unread: 0}, 'a'), 403);
  assert.equal(await seen('a'), 200);
});
test('a private wish to reveal is not told, the opened profile is', async () => {
  await chat(); await seen('a'); await seen('b');
  ok(await call('requestProfileReveal', {sessionId: 'a_b'}, 'a'));
  await sleep(2500);
  assert.deepEqual([(await entry('a')).unread, (await entry('b')).unread], [0, 0]);
  ok(await call('requestProfileReveal', {sessionId: 'a_b'}, 'b'));
  await settles(['revealed', 2, true, false, null, false, 1], ['revealed', 2, true, false, null, false, 1]);
});
test('blocking hides it for both, unblocking brings it back without a mark', async () => {
  await chat(); await say('m1', 'a');
  await settles(['hiddenChat', 2, false, false, 'selam', true, 0], ['hiddenChat', 2, true, false, 'selam', false, 3]);
  await db.doc('blocks/b_a').set({blockerUid: 'b', blockedUid: 'a', createdAt: Timestamp.now()});
  await settles(null, null);
  await db.doc('blocks/b_a').delete();
  await settles(['hiddenChat', 2, false, false, 'selam', true, 0], ['hiddenChat', 2, true, false, 'selam', false, 0]);
});
test('it goes with an ended match and with an erased account', async () => {
  await settles(['questions', 0, true, false, null, false, 1], ['questions', 0, true, false, null, false, 1]);
  ok(await call('endMatch', {otherUid: 'b'}, 'a'));
  await settles(null, null);
  await db.doc('discoverySessions/a_b').update({status: 'questions'});
  await settles(['questions', 0, true, false, null, false, 1], ['questions', 0, true, false, null, false, 1]);
  await signUp('b'); ok(await call('deleteAccount', {}, 'b')); await signUp('b');
  await settles(null, null);
});
test('an incomplete record does not stop the others', async () => {
  await db.doc('discoverySessions/b_c').set({userAUid: 'b', userBUid: 'c', status: 'questions'});
  for (let i = 0; i < 100 && !await entry('c', 'b_c'); i++) await sleep(200);
  assert.deepEqual(short(await entry('c', 'b_c')), ['questions', 0, true, false, null, false, 1]);
  await settles(['questions', 0, true, false, null, false, 1], ['questions', 0, true, false, null, false, 1]);
});
