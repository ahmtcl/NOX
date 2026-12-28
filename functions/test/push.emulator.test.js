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

const phone = 'x'.repeat(30);
const register = (user, token = `${phone}-${user}`, language = 'tr') => call('registerDevice', {token, language}, user);
const told = async () => (await db.collection('pushOutbox').get()).docs.map(d => d.data()).sort((a, b) => a.at.toMillis() - b.at.toMillis()).map(d => `${d.uid} ${d.kind}`);
async function hears(expected) {
  let now;
  for (let i = 0; i < 100; i++) {
    if ((now = await told()).length >= expected.length) break;
    await sleep(200);
  }
  await sleep(700);
  assert.deepEqual((await told()).sort(), [...expected].sort());
}
const quiet = async () => { await sleep(700); for (const d of (await db.collection('pushOutbox').get()).docs) await d.ref.delete(); };
const ready = async () => { await chat(); await seen('a'); await seen('b'); ok(await register('a')); ok(await register('b')); };

test('a run of messages rings once, until they look; the writer hears nothing', async () => {
  await ready();
  for (const id of ['m1', 'm2', 'm3']) { await say(id, 'a', 'gizli söz'); await sleep(300); }
  await settles(['hiddenChat', 2, false, false, 'gizli söz', true, 0], ['hiddenChat', 2, true, false, 'gizli söz', false, 3]);
  await hears(['b messages']);
  await seen('b'); await say('m4', 'a'); await hears(['b messages', 'b messages']);
  await db.doc('inbox/b/chats/a_b').update({pushedAt: Timestamp.fromMillis(Date.now() - 11 * 60 * 1000)});
  await say('m5', 'a'); await hears(['b messages', 'b messages', 'b messages']);
});
test('it names nobody and repeats nothing, in the language of the phone', async () => {
  await ready(); ok(await register('b', `${phone}-en`, 'en'));
  await say('m1', 'a', 'gizli söz'); await hears(['b messages', 'b messages']);
  const sent = (await db.collection('pushOutbox').get()).docs.map(d => d.data().message);
  assert.deepEqual(sent.map(m => m.data), [{open: 'room'}, {open: 'room'}]);
  for (const {token, ...m} of sent) assert.doesNotMatch(JSON.stringify(m), /gizli|Ada|Burak|a_b/);
  assert.equal(new Set(sent.map(m => m.notification.body)).size, 2);
});
test('a match, an answer and an opened profile are told; a private wish is not', async () => {
  ok(await register('a')); ok(await register('b'));
  await settles(['questions', 0, true, false, null, false, 1], ['questions', 0, true, false, null, false, 1]);
  await quiet();
  await db.doc('matches/a_c').set({userAUid: 'a', userBUid: 'c', status: 'active'}); await hears(['a matches']);
  await db.doc('matches/a_c').update({updatedAt: Timestamp.now()}); await db.doc('matches/a_c').update({status: 'ended'});
  await hears(['a matches']);
  await seen('a'); await seen('b'); await answer('q1', 'a'); await hears(['a matches', 'b turns']);
  await db.doc('discoverySessions/a_b').update({status: 'hiddenChat', currentQuestionIndex: 2}); await sleep(1500); await quiet();
  ok(await call('requestProfileReveal', {sessionId: 'a_b'}, 'a')); await sleep(1500); assert.deepEqual(await told(), []);
  ok(await call('requestProfileReveal', {sessionId: 'a_b'}, 'b')); await hears(['a reveals', 'b reveals']);
});
test('a kind that is off, a block and a closed account stay silent', async () => {
  await ready();
  assert.equal(await patch('notificationSettings/b', {messages: false}, 'b'), 200);
  await say('m1', 'a'); await settles(['hiddenChat', 2, false, false, 'selam', true, 0], ['hiddenChat', 2, true, false, 'selam', false, 1]);
  await hears([]);
  assert.equal(await patch('notificationSettings/b', {messages: true}, 'b'), 200);
  await seen('b');
  await db.doc('standing/b').set({status: 'closed', reason: 'spam', until: Timestamp.fromDate(new Date('9999-01-01T00:00:00Z'))});
  await say('m2', 'a'); await sleep(1500); await hears([]);
});
test('settings are the member’s own and only on or off', async () => {
  for (const [path, data, user, code] of [['a', {turns: false, matches: true}, 'a', 200], ['a', {turns: false}, 'b', 403],
    ['a', {turns: 'no'}, 'a', 403], ['a', {other: true}, 'a', 403]]) assert.equal(await patch(`notificationSettings/${path}`, data, user), code);
  assert.equal(await read('notificationSettings/a', 'a'), 200); assert.equal(await read('notificationSettings/a', 'b'), 403);
});
test('a phone belongs to the last account, is seen by nobody and goes with the account', async () => {
  for (const data of [{}, {token: 'short', language: 'tr'}, {token: `${phone} x`, language: 'tr'}, {token: phone, language: 'de'}, {token: phone, language: 'tr', uid: 'b'}])
    assert.equal((await call('registerDevice', data, 'a')).status, 400);
  assert.equal((await call('registerDevice', {token: phone, language: 'tr'}, null)).status, 401);
  ok(await register('a', phone)); ok(await register('b', phone));
  const all = async () => (await db.collection('devices').get()).docs;
  assert.deepEqual((await all()).map(d => d.data().uid), ['b']);
  assert.equal(await read(`devices/${(await all())[0].id}`, 'b'), 403);
  for (let i = 0; i < 11; i++) ok(await register('a', `${phone}${i}`));
  const own = (await all()).filter(d => d.data().uid === 'a').map(d => d.data().token);
  assert.equal(own.length, 10); assert.ok(!own.includes(`${phone}0`));
  await signUp('a'); ok(await call('deleteAccount', {}, 'a')); await signUp('a');
  assert.deepEqual((await all()).map(d => d.data().uid), ['b']);
});
