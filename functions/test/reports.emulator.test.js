'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const wipe = require('./wipe');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {setAdmin} = require('../scripts/set-admin');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST) throw Error('Demo emulators required');
const admin = initializeApp({projectId: project, storageBucket: `${project}.appspot.com`}), db = getFirestore(admin), auth = getAuth(admin), tokens = {};
const store = `http://${process.env.FIRESTORE_EMULATOR_HOST}`, base = `projects/${project}/databases/(default)/documents`;
const post = (url, body, user) => fetch(url, {method: 'POST',
  headers: {'Content-Type': 'application/json', ...(user ? {Authorization: `Bearer ${tokens[user]}`} : {})}, body: JSON.stringify(body)});
async function call(name, data = {}, user = 'boss') {
  const r = await post(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {data}, user);
  return {status: r.status, ...await r.json()};
}
const ok = r => { assert.equal(r.status, 200, JSON.stringify(r)); return r.result; };
const refused = (r, reason) => assert.equal(r.error?.details?.reason, reason, JSON.stringify(r));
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
const say = (id, user) => write(`conversations/a_b/messages/${id}`, {messageId: id, conversationId: 'a_b', senderUid: user, text: 'selam'}, user);
const report = (id, from, to, reason, extra = {}) => db.doc(`reports/${id}`).set({reporterUid: from, reportedUid: to, reason, status: 'pending', createdAt: Timestamp.now(), ...extra});
const decide = (uid, action, reports, extra = {}, user) => call('decideReport', {uid, action, reports, ...extra}, user);
const status = async id => (await db.doc(`reports/${id}`).get()).data().status;
const standing = async uid => (await db.doc(`standing/${uid}`).get()).data();
const people = ['boss', 'a', 'b', 'c'];
async function signUp(uid, email = `${uid}@test.invalid`) {
  await auth.deleteUser(uid).catch(() => {});
  await auth.createUser({uid, email, emailVerified: true, password: 'EmulatorPass123!'});
  tokens[uid] = (await (await post(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
    {email, password: 'EmulatorPass123!', returnSecureToken: true})).json()).idToken;
}
const person = async (uid, name) => {
  await db.doc(`profiles/${uid}`).set({uid, displayName: name, age: 30, birthDate: Timestamp.fromDate(new Date(Date.UTC(new Date().getUTCFullYear() - 30, 0, 1))), bio: `${name} bio`});
  await db.doc(`publicProfiles/${uid}`).set({uid, age: 30, discoveryEnabled: true});
};
before(async () => { for (const uid of people) await signUp(uid); });
beforeEach(async () => {
  await wipe();
  await setAdmin(auth, 'boss', true);
  await person('a', 'Ada'); await person('b', 'Burak'); await person('c', 'Can');
  const at = Timestamp.now(), pair = {userAUid: 'a', userBUid: 'b', createdAt: at, updatedAt: at};
  await db.doc('serverSecurity/normalChat').set({canonicalBlocksReady: true});
  await db.doc('interactions/a_b').set({fromUid: 'a', toUid: 'b', type: 'like', createdAt: at});
  await db.doc('interactions/b_a').set({fromUid: 'b', toUid: 'a', type: 'like', createdAt: at});
  await db.doc('matches/a_b').set({...pair, status: 'active'});
  await db.doc('discoverySessions/a_b').set({...pair, status: 'hiddenChat', questionIds: ['q1', 'q2', 'q3'], currentQuestionIndex: 2, userAWantsReveal: false, userBWantsReveal: false});
  await db.doc('conversations/a_b').set({...pair, matchId: 'a_b'});
});
after(() => deleteApp(admin));

test('only an administrator reads or decides, and losing the right works at once', async () => {
  await report('r1', 'a', 'b', 'threat');
  const each = async (user, code) => {
    for (const [name, data] of [['getReports', {}], ['getReport', {uid: 'b'}], ['decideReport', {uid: 'b', action: 'warn', reason: 'threat', reports: ['r1']}],
      ['getRestricted', {}], ['liftRestriction', {uid: 'b'}]]) assert.equal((await call(name, data, user)).status, code, name);
  };
  await each('a', 403); await each('b', 403); await each(null, 401);
  await setAdmin(auth, 'boss', false);
  await each('boss', 403);
  assert.equal(await status('r1'), 'pending');
});
test('one entry per member: dangerous reasons first, then how many people wrote', async () => {
  await report('r1', 'a', 'c', 'spam'); await report('r2', 'b', 'c', 'other'); await report('r3', 'b', 'c', 'spam');
  await report('r4', 'c', 'a', 'other'); await report('r5', 'a', 'b', 'threat', {details: ' Adresimi biliyor. '});
  await report('r6', 'c', 'b', 'spam', {status: 'resolved'});
  const {total, items} = ok(await call('getReports'));
  assert.equal(total, 3);
  assert.deepEqual(items.map(i => [i.uid, i.name, i.people, i.urgent, i.reasons]),
    [['b', 'Burak', 1, true, ['threat']], ['c', 'Can', 2, false, ['spam', 'other']], ['a', 'Ada', 1, false, ['other']]]);
  const one = ok(await call('getReport', {uid: 'b'}));
  assert.deepEqual(one.reports.map(r => [r.id, r.by, r.reason, r.details]), [['r5', 0, 'threat', 'Adresimi biliyor.']]);
  assert.deepEqual([one.reporters[0].name, one.texts, one.restriction, one.history], ['Ada', ['Burak bio'], null, []]);
});
test('only the conversation with the person who reported is shown', async () => {
  const at = seconds => Timestamp.fromMillis(Date.UTC(2026, 0, 1) + seconds * 1000);
  await db.doc('discoverySessions/a_b/answers/q1_b').set({userUid: 'b', text: 'bir', createdAt: at(1)});
  await db.doc('discoveryConversations/discovery_a_b/messages/m').set({senderUid: 'a', text: 'iki', createdAt: at(2)});
  await db.doc('conversations/a_b/messages/m').set({senderUid: 'b', text: 'üç', createdAt: at(3)});
  await db.doc('conversations/b_c/messages/m').set({senderUid: 'b', text: 'özel', createdAt: at(4)});
  await report('r1', 'a', 'b', 'harassment');
  const {reporters} = ok(await call('getReport', {uid: 'b'}));
  assert.deepEqual(reporters.map(r => r.messages.map(m => [m.byReported, m.text])), [[[true, 'bir'], [false, 'iki'], [true, 'üç']]]);
});
test('what concerns children comes first, whatever else is waiting', async () => {
  await report('r1', 'a', 'b', 'threat'); await report('r2', 'c', 'b', 'scam');
  await report('r3', 'a', 'c', 'underage');
  assert.deepEqual(ok(await call('getReports')).items.map(i => [i.uid, i.urgent, i.reasons]), [['c', true, ['underage']], ['b', true, ['threat', 'scam']]]);
  await report('r4', 'c', 'a', 'childSafety');
  ok(await decide('a', 'close', ['r4'], {reason: 'childSafety'}));
  assert.equal((await standing('a')).reason, 'childSafety');
});
test('a dismissed report closes without touching the member, and a newer one stays', async () => {
  await report('r1', 'a', 'b', 'spam'); await report('r2', 'c', 'b', 'spam');
  ok(await decide('b', 'dismiss', ['r1']));
  assert.deepEqual([await status('r1'), await status('r2'), await standing('b')], ['resolved', 'pending', undefined]);
  refused(await decide('b', 'dismiss', ['r1']), 'changed');
  refused(await decide('b', 'warn', ['r1', 'r2'], {reason: 'spam'}), 'changed');
  assert.equal(await status('r2'), 'pending');
});
test('a decision must be complete and about this member', async () => {
  await report('r1', 'a', 'b', 'spam');
  for (const [action, ids, extra] of [['warn', ['r1'], {}], ['suspend', ['r1'], {reason: 'spam'}], ['suspend', ['r1'], {reason: 'spam', days: 2}],
    ['close', ['r1'], {reason: 'spam', days: 7}], ['dismiss', ['r1'], {reason: 'spam'}], ['dismiss', [], {}], ['close', ['r1'], {reason: 'x'}],
    ['ban', ['r1'], {reason: 'spam'}], ['close', ['r1', 'r1'], {reason: 'spam'}], ['close', ['a/b'], {reason: 'spam'}]])
    assert.equal((await decide('b', action, ids, extra)).status, 400, `${action} ${JSON.stringify(extra)}`);
  assert.equal((await decide('c', 'close', ['r1'], {reason: 'spam'})).status, 400);
  assert.equal(await status('r1'), 'pending');
});
test('a warning is read once and closes nothing', async () => {
  await report('r1', 'a', 'b', 'spam');
  ok(await decide('b', 'warn', ['r1'], {reason: 'spam'}));
  const {at, until, ...told} = await standing('b');
  assert.deepEqual(told, {status: 'warned', reason: 'spam', seen: false});
  assert.equal(await say('m1', 'b'), 200);
  ok(await call('getMembership', {}, 'b'));
  ok(await call('acknowledgeWarning', {}, 'b'));
  assert.equal((await standing('b')).seen, true);
  assert.equal(await read('standing/b', 'b'), 200);
  assert.equal(await read('standing/b', 'a'), 403);
  assert.equal(await write('standing/a', {status: 'warned'}, 'a'), 403);
});
test('a suspended member can neither use the app nor be found, until the time is over', async () => {
  const seen = async () => ok(await call('getAnonymousProfiles', {uids: ['b']}, 'a')).profiles.length;
  const deck = async () => ok(await call('getAnonymousProfiles', {limit: 10}, 'c')).profiles.map(p => p.uid);
  await db.doc('interactions/b_c').set({fromUid: 'b', toUid: 'c', type: 'like', createdAt: Timestamp.now()});
  const interest = async () => ok(await call('getIncomingSummary', {}, 'c')).likes;
  assert.deepEqual([await say('m1', 'b'), await read('profiles/b', 'b'), await seen(), await deck(), await interest()], [200, 200, 1, ['a', 'b'], 1]);
  await report('r1', 'a', 'b', 'harassment');
  ok(await decide('b', 'suspend', ['r1'], {reason: 'harassment', days: 7}));
  assert.deepEqual([await say('m2', 'b'), await read('profiles/b', 'b'), await read('matches/a_b', 'b'), await read('conversations/a_b/messages/m1', 'b')], [403, 403, 403, 403]);
  for (const [name, data] of [['getMembership', {}], ['getAnonymousProfiles', {}], ['submitDiscoveryInteraction', {fromUid: 'b', toUid: 'c', type: 'like'}], ['endMatch', {otherUid: 'a'}], ['getProfileRevealState', {sessionId: 'a_b'}]]) {
    const r = await call(name, data, 'b');
    assert.equal(r.status, 403, name); refused(r, 'restricted');
  }
  assert.equal(await read('standing/b', 'b'), 200);
  assert.deepEqual([await seen(), await deck(), await interest(), await say('m3', 'a')], [0, ['a'], 0, 200]);
  assert.equal((await call('getProfileRevealState', {sessionId: 'a_b'}, 'a')).status, 403);
  await db.doc('standing/b').update({until: Timestamp.fromMillis(Date.now() - 1000)});
  assert.deepEqual([await say('m4', 'b'), await seen(), await deck(), await interest()], [200, 1, ['a', 'b'], 1]);
});
test('a shorter pause never shortens a closure, and a warning cannot replace it', async () => {
  for (const id of ['r1', 'r2', 'r3']) await report(id, 'a', 'b', 'scam');
  ok(await decide('b', 'close', ['r1'], {reason: 'scam'}));
  ok(await decide('b', 'suspend', ['r2'], {reason: 'spam', days: 1}));
  assert.deepEqual([(await standing('b')).status, (await standing('b')).reason], ['closed', 'scam']);
  refused(await decide('b', 'warn', ['r3'], {reason: 'spam'}), 'restricted');
  const {items} = ok(await call('getRestricted'));
  assert.deepEqual(items, [{uid: 'b', name: 'Burak', age: 30, status: 'closed', reason: 'scam', until: null}]);
  assert.deepEqual(ok(await call('getReport', {uid: 'b'})).restriction, {status: 'closed', reason: 'scam', until: null});
});
test('a restriction can be lifted, and every decision stays on record', async () => {
  await report('r1', 'a', 'b', 'scam');
  ok(await decide('b', 'close', ['r1'], {reason: 'scam'}));
  ok(await call('liftRestriction', {uid: 'b'}));
  refused(await call('liftRestriction', {uid: 'b'}), 'changed');
  assert.equal(await say('m1', 'b'), 200);
  const log = (await db.collection('moderation').get()).docs.map(d => d.data());
  assert.deepEqual(log.map(d => `${d.uid} ${d.action} ${d.by}`).sort(), ['b close boss', 'b lift boss']);
  assert.deepEqual(ok(await call('getReport', {uid: 'b'})).history.map(h => h.action), ['lift', 'close']);
  assert.equal(await read(`moderation/${(await db.collection('moderation').get()).docs[0].id}`, 'boss'), 403);
});
test('an administrator is never restricted from the app', async () => {
  await report('r1', 'a', 'boss', 'spam');
  refused(await decide('boss', 'close', ['r1'], {reason: 'spam'}), 'administrator');
  ok(await decide('boss', 'dismiss', ['r1']));
});
test('a restricted member may erase the account but not return with the same address', async t => {
  t.after(async () => { await auth.deleteUser('b2').catch(() => {}); await signUp('b'); });
  await report('r1', 'a', 'b', 'scam');
  ok(await decide('b', 'close', ['r1'], {reason: 'scam'}));
  await signUp('b'); // a fresh sign-in
  ok(await call('deleteAccount', {}, 'b'));
  assert.equal((await db.doc('profiles/b').get()).exists, false);
  const barred = await db.collection('barred').get();
  assert.equal(barred.size, 1);
  assert.ok(!JSON.stringify([barred.docs[0].id, barred.docs[0].data()]).includes('test.invalid'));
  await signUp('b2', 'B@test.invalid'); await person('b2', 'Yeni');
  for (let i = 0; i < 50 && !await standing('b2'); i++) await new Promise(r => setTimeout(r, 200));
  assert.equal((await standing('b2')).status, 'closed');
  refused(await call('getMembership', {}, 'b2'), 'restricted');
  // Lifting it opens the address again too.
  ok(await call('liftRestriction', {uid: 'b2'}));
  assert.equal((await db.collection('barred').get()).size, 0);
});
test('erasing an account in good standing leaves neither a mark nor a warning', async t => {
  t.after(() => signUp('b'));
  await report('r1', 'a', 'b', 'spam');
  ok(await decide('b', 'warn', ['r1'], {reason: 'spam'}));
  await signUp('b');
  ok(await call('deleteAccount', {}, 'b'));
  assert.deepEqual([await standing('b'), (await db.collection('barred').get()).size, await status('r1')], [undefined, 0, 'resolved']);
});
