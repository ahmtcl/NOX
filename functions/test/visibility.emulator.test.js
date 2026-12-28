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

const FOREVER = Timestamp.fromDate(new Date('9999-01-01T00:00:00Z'));
const deluxe = (uid, expiresAt = FOREVER) => db.doc(`memberships/${uid}`).set({plan: 'deluxe', expiresAt});
const set = (mode, user = 'b', days) => call('setVisibility', {mode, ...(days ? {days} : {})}, user);
const deck = async user => ok(await call('getAnonymousProfiles', {limit: 10}, user)).profiles.map(p => p.uid);
const card = async user => (await db.doc(`publicProfiles/${user}`).get()).data();
const refused = (r, reason) => { assert.equal(r.error?.details?.reason, reason, JSON.stringify(r)); };
const past = Timestamp.fromMillis(Date.now() - 1000);
const like = (fromUid, toUid) => db.doc(`interactions/${fromUid}_${toUid}`).set({fromUid, toUid, type: 'like', createdAt: Timestamp.now()});

test('on a break a member is not found, finds nobody, and comes back by the clock', async () => {
  assert.deepEqual([await deck('c'), await deck('b')], [['a', 'b'], ['c']]);
  ok(await set('away', 'b', 7));
  const left = (await card('b')).visibility.until.toMillis() - Date.now();
  assert.ok(left > 6.9 * 864e5 && left <= 7 * 864e5);
  assert.deepEqual([await deck('c'), await deck('b')], [['a'], []]);
  await db.doc('publicProfiles/b').update({'visibility.until': past});
  assert.deepEqual([await deck('c'), await deck('b')], [['a', 'b'], ['c']]);
  ok(await set('away')); assert.equal((await card('b')).visibility.until, null);
  assert.deepEqual(await deck('c'), ['a']);
  ok(await set('open')); assert.equal((await card('b')).visibility, undefined);
  assert.deepEqual(await deck('c'), ['a', 'b']);
});
test('a match learns of the break and nothing more, and the phone stays silent', async () => {
  ok(await call('registerDevice', {token: 'x'.repeat(30), language: 'tr'}, 'b'));
  await sleep(1500);
  for (const d of (await db.collection('pushOutbox').get()).docs) await d.ref.delete();
  ok(await set('away', 'b', 1));
  const seen = async user => ok(await call('getAnonymousProfiles', {uids: ['b']}, user)).profiles[0];
  assert.equal((await seen('a')).away, true); assert.equal((await seen('a')).visibility, undefined);
  assert.equal('away' in await seen('c'), false);
  // Being away does not take the member's own matches from them.
  assert.equal(ok(await call('getAnonymousProfiles', {uids: ['a']}, 'b')).profiles[0].uid, 'a');
  assert.equal(await answer('q1', 'a'), 200); await sleep(2500);
  assert.equal((await db.collection('pushOutbox').get()).size, 0);
  assert.equal((await db.doc('inbox/b/chats/a_b').get()).data().unread > 0, true);
  ok(await set('open')); assert.equal('away' in await seen('a'), false);
});
test('incognito needs Deluxe and meets only the people they chose', async () => {
  refused(await set('incognito'), 'premiumRequired'); assert.equal((await card('b')).visibility, undefined);
  await deluxe('b'); ok(await set('incognito'));
  assert.deepEqual([await deck('c'), await deck('b')], [['a'], ['c']]);
  await like('b', 'c'); assert.deepEqual(await deck('c'), ['a', 'b']);
  await db.doc('interactions/b_c').update({type: 'pass'}); assert.deepEqual(await deck('c'), ['a']);
  await like('b', 'c'); await db.doc('interactions/b_a').update({type: 'like'});
  assert.equal('away' in ok(await call('getAnonymousProfiles', {uids: ['b']}, 'a')).profiles[0], false);
});
test('when the plan ends an incognito member is shown to nobody until they choose', async () => {
  await deluxe('b'); ok(await set('incognito')); await like('b', 'c');
  await deluxe('b', past);
  assert.deepEqual([await deck('c'), await deck('b')], [['a'], []]);
  refused(await set('incognito'), 'premiumRequired');
  assert.deepEqual((await card('b')).visibility, {mode: 'incognito'});
  ok(await set('open')); assert.deepEqual(await deck('c'), ['a', 'b']);
});
test('a break taken while incognito ends in incognito, never in the open', async () => {
  await deluxe('b'); ok(await set('incognito'));
  ok(await set('away', 'b', 7)); ok(await set('away', 'b', 1));
  await db.doc('publicProfiles/b').update({'visibility.until': past});
  assert.deepEqual([await deck('c'), await deck('b')], [['a'], ['c']]);
  ok(await set('away')); await deluxe('b', past);
  ok(await set('back')); assert.deepEqual((await card('b')).visibility, {mode: 'incognito'});
  assert.deepEqual([await deck('c'), await deck('b')], [['a'], []]);
  ok(await set('open')); ok(await set('away')); ok(await set('back'));
  assert.equal((await card('b')).visibility, undefined);
});
test('no boost is spent on someone who cannot be found', async () => {
  await deluxe('b');
  for (const mode of ['away', 'incognito']) { ok(await set(mode)); refused(await call('activateBoost', {}, 'b'), 'hidden'); }
  await db.doc('boosts/b').set({until: FOREVER});
  assert.deepEqual(await deck('c'), ['a']);
  await db.doc('boosts/b').delete();
  ok(await set('open')); ok(await call('activateBoost', {}, 'b'));
});
test('the photo in discovery follows the same choice', async () => {
  const look = async () => (await call('getDiscoveryPhoto', {uid: 'b'}, 'c')).status;
  const {findable} = require('../visibility');
  const reach = async () => (await findable((...refs) => db.getAll(...refs), 'c', [await db.doc('publicProfiles/b').get()])).has('b');
  assert.equal(await reach(), true); ok(await set('away'));
  assert.equal(await reach(), false); assert.equal(await look(), 403);
});
test('the app cannot write it itself; an old hidden card counts as a break', async () => {
  const until = {mode: 'incognito'};
  const direct = (fields, user = 'b') => fetch(`${store}/v1/${base}/publicProfiles/b?${Object.keys(fields).map(k => `updateMask.fieldPaths=${k}`).join('&')}`, {method: 'PATCH',
    headers: {'Content-Type': 'application/json', Authorization: `Bearer ${tokens[user]}`}, body: JSON.stringify({fields})}).then(r => r.status);
  const value = {mapValue: {fields: {mode: {stringValue: until.mode}}}};
  assert.equal(await direct({visibility: value}), 403);
  assert.equal(await direct({city: {stringValue: 'İzmir'}}), 200);
  ok(await set('away'));
  assert.equal(await direct({city: {stringValue: 'Bursa'}}), 200);
  assert.equal(await direct({visibility: value}), 403);
  assert.equal(await direct({visibility: {nullValue: null}}), 403);
  ok(await set('open')); assert.equal(await direct({discoveryEnabled: {booleanValue: false}}), 200);
  assert.deepEqual([await deck('c'), await deck('b')], [['a'], []]);
  ok(await set('open')); assert.deepEqual(await deck('c'), ['a', 'b']);
  for (const data of [{}, {mode: 'x'}, {mode: 'away', days: 3}, {mode: 'open', days: 1}, {mode: 'away', uid: 'a'}])
    assert.equal((await call('setVisibility', data, 'b')).status, 400);
  assert.equal((await call('setVisibility', {mode: 'away'}, null)).status, 401);
  await db.doc('profiles/b').update({birthDate: null}); refused(await set('open'), 'incomplete');
});
