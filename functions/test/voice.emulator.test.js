'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const wipe = require('./wipe');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {getStorage} = require('firebase-admin/storage');
const {setAdmin} = require('../scripts/set-admin');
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
  await db.doc(`profiles/${uid}`).set({uid, displayName: name, age: 30, birthDate: Timestamp.fromDate(new Date(Date.UTC(1995, 0, 1))), bio: `${name} bio`});
  await db.doc(`publicProfiles/${uid}`).set({uid, age: 30, discoveryEnabled: true});
};
// Two seconds of a plain tone, with a note in its header.
const TONE = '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';
const altered = (from, change) => { const bytes = Buffer.from(TONE, 'base64'); change(bytes, bytes.indexOf(from)); return bytes.toString('base64'); };
const send = (user = 'a', audio = TONE, extra = {}) => call('sendVoice', {sessionId: 'a_b', audio, ...extra}, user);
const hear = (messageId, user = 'b') => call('getVoice', {sessionId: 'a_b', messageId}, user);
const files = async () => (await getStorage(admin).bucket().getFiles({prefix: 'voices/'}))[0].map(f => f.name);
const messages = async () => (await db.collection('discoveryConversations/discovery_a_b/messages').get()).docs.map(doc => doc.data());
before(async () => { for (const uid of people) await signUp(uid); });
beforeEach(async () => {
  await wipe();
  await getStorage(admin).bucket().deleteFiles({prefix: 'voices/'});
  await setAdmin(auth, 'boss', true);
  await person('a', 'Ada'); await person('b', 'Burak'); await person('c', 'Can');
  const at = Timestamp.now(), pair = {userAUid: 'a', userBUid: 'b', createdAt: at, updatedAt: at};
  await db.doc('discoverySessions/a_b').set({...pair, status: 'revealed', questionIds: ['q1', 'q2', 'q3'], currentQuestionIndex: 2, userAWantsReveal: true, userBWantsReveal: true});
  await db.doc('discoveryConversations/discovery_a_b').set({...pair, sessionId: 'a_b'});
});
after(() => deleteApp(admin));

test('a voice reaches the other one, without notes about the phone', async () => {
  // Opening the photos is news too; let its count settle before the voice.
  const entry = async () => (await db.doc('inbox/b/chats/a_b').get()).data();
  let before = 0, still = 0;
  for (let i = 0; i < 120 && still < 6; i++) {
    const now = (await entry())?.unread ?? 0;
    still = now && now === before ? still + 1 : 0; before = now;
    await new Promise(r => setTimeout(r, 500));
  }
  assert.ok(before > 0);
  const sent = ok(await send());
  assert.equal(sent.seconds, 2);
  const [message] = await messages();
  assert.deepEqual({...message, createdAt: 0}, {id: sent.id, conversationId: 'discovery_a_b', senderUid: 'a', voice: 2, createdAt: 0});
  assert.equal(await read(`discoveryConversations/discovery_a_b/messages/${sent.id}`, 'b'), 200);
  for (const user of ['a', 'b']) {
    const audio = Buffer.from(ok(await hear(sent.id, user)).audio, 'base64');
    assert.equal(audio.length, Buffer.from(TONE, 'base64').length);
    assert.equal(audio.indexOf('udta'), -1); assert.equal(audio.indexOf('phone'), -1);
    assert.ok(audio.indexOf('mdat') > 0);
  }
  for (let i = 0; i < 40 && !(await entry()).voice; i++) await new Promise(r => setTimeout(r, 500));
  const {voice, text, mine, unread} = await entry();
  assert.deepEqual([voice, text, mine, unread], [2, null, false, before + 1]);
});
test('no voice before the photos are open, nor for or from anyone else', async () => {
  const {id} = ok(await send());
  assert.equal((await hear(id, 'c')).status, 403); assert.equal((await hear(id, null)).status, 401);
  assert.equal((await send('c')).status, 403); assert.equal((await send(null)).status, 401);
  await db.doc('discoverySessions/a_b').update({status: 'hiddenChat'});
  refused(await send(), 'notRevealed'); ok(await hear(id));
  for (const status of ['questions', 'closed']) {
    await db.doc('discoverySessions/a_b').update({status});
    assert.equal((await send()).status, 403); assert.equal((await hear(id)).status, 403);
  }
  await db.doc('discoverySessions/a_b').update({status: 'revealed'});
  await db.doc('blocks/b_a').set({blockerUid: 'b', blockedUid: 'a'});
  assert.equal((await send()).status, 403); assert.equal((await hear(id)).status, 403);
  await db.doc('blocks/b_a').delete();
  await db.doc('standing/a').set({status: 'suspended', reason: 'threat', until: Timestamp.fromMillis(Date.now() + 1e6)});
  assert.equal((await send()).status, 403);
  assert.equal((await messages()).length, 1); assert.equal((await files()).length, 1);
});
test('only one sound of at most a minute is taken', async () => {
  const long = seconds => altered('mvhd', (bytes, at) => bytes.writeUInt32BE(bytes.readUInt32BE(at + 16) * seconds, at + 20));
  assert.equal(ok(await send('a', long(60))).seconds, 60);
  for (const audio of [long(63), long(0), altered('soun', (bytes, at) => bytes.write('vide', at)), altered('ftyp', (bytes, at) => bytes.write('xxxx', at)),
    altered('moov', (bytes, at) => bytes.writeUInt32BE(9e6, at - 4)), TONE.slice(0, 400), 'AAAA', '', 'ş', 5, null, 'A'.repeat(1.5e6)])
    assert.equal((await send('a', audio)).status, 400);
  for (const extra of [{sessionId: '../x_y'}, {sessionId: 5}, {seconds: 4}]) assert.equal((await send('a', TONE, extra)).status, 400);
  assert.equal((await hear('../x')).status, 400); assert.equal((await hear('none')).status, 404);
  assert.equal((await files()).length, 1);
});
test('a voice counts with the written messages', async () => {
  await db.doc('messageRates/a').set({since: Timestamp.now(), count: 19, message: 'x/y'});
  const {id} = ok(await send());
  assert.deepEqual([(await db.doc('messageRates/a').get()).data().count, (await db.doc('messageRates/a').get()).data().message], [20, `discovery_a_b/${id}`]);
  refused(await send(), 'tooFast');
  assert.equal((await files()).length, 1); assert.equal((await messages()).length, 1);
  await db.doc('messageRates/a').update({since: Timestamp.fromMillis(Date.now() - 61000)});
  ok(await send()); assert.equal((await db.doc('messageRates/a').get()).data().count, 1);
});
test('the app can neither write a voice itself nor open the file', async () => {
  assert.equal(await write('discoveryConversations/discovery_a_b/messages/m1', {id: 'm1', conversationId: 'discovery_a_b', senderUid: 'a', text: 'selam'}, 'a'), 200);
  assert.equal(await write('discoveryConversations/discovery_a_b/messages/m2', {id: 'm2', conversationId: 'discovery_a_b', senderUid: 'a', text: 'selam', voice: '2'}, 'a'), 403);
  const {id} = ok(await send());
  const url = `http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}/v0/b/${project}.appspot.com/o/${encodeURIComponent(`voices/a_b/${id}.m4a`)}?alt=media`;
  for (const user of ['a', 'b']) assert.equal((await fetch(url, {headers: {Authorization: `Firebase ${tokens[user]}`}})).status, 403);
});
test('an administrator hears only what a reporter was sent', async () => {
  const {id} = ok(await send());
  const listen = (extra = {}, user = 'boss') => call('getReportedVoice', {uid: 'a', session: 'a_b', id, ...extra}, user);
  assert.equal((await listen()).status, 403);
  await report('r0', 'c', 'a', 'spam'); assert.equal((await listen()).status, 403);
  await report('r1', 'b', 'a', 'harassment');
  const shown = ok(await call('getReport', {uid: 'a'}, 'boss')).reporters.flatMap(r => r.messages);
  assert.deepEqual(shown.map(({at, ...m}) => m), [{byReported: true, text: '', voice: {session: 'a_b', id, seconds: 2}}]);
  assert.ok(ok(await listen()).audio.length > 1000);
  assert.equal((await listen({}, 'b')).status, 403); assert.equal((await listen({uid: 'b'})).status, 403);
  assert.equal((await listen({session: 'x_y'})).status, 403); assert.equal((await listen({id: '../a'})).status, 400);
});
test('recordings go with either account, and only those', async () => {
  ok(await send('b'));
  await getStorage(admin).bucket().file('voices/a_bc/m.m4a').save('other');
  ok(await call('deleteAccount', {}, 'a'));
  assert.deepEqual(await files(), ['voices/a_bc/m.m4a']);
});
