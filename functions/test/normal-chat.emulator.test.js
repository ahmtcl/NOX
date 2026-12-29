'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const wipe = require('./wipe');
const adminApp = require('firebase-admin/app');
const {getFirestore: adminFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth: adminAuth} = require('firebase-admin/auth');
const {initializeApp, deleteApp} = require('firebase/app');
const {getAuth, connectAuthEmulator, signInWithEmailAndPassword} = require('firebase/auth');
const {getFirestore, connectFirestoreEmulator, doc, collection, setDoc, getDocFromServer,
  getDocs, query, where, orderBy, limit, startAfter, onSnapshot, serverTimestamp, updateDoc,
  deleteDoc, setLogLevel, terminate, writeBatch} = require('firebase/firestore');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST) throw Error('Demo Auth/Functions/Firestore emulators required');
const admin = adminApp.initializeApp({projectId: project});
const db = adminFirestore(admin), auth = adminAuth(admin), clients = {}, tokens = {};
setLogLevel('silent');
async function call(name, user = 'a', extra = {}) {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {
    method: 'POST', headers: {'Content-Type': 'application/json',
      ...(user ? {Authorization: `Bearer ${tokens[user] ?? user}`} : {})},
    body: JSON.stringify({data: {userAUid: 'a', userBUid: 'b', ...extra}})});
  return {status: r.status, ...await r.json()};
}
function ok(r) { assert.equal(r.status, 200, JSON.stringify(r)); return r.result; }
function denied(r) { assert.equal(r.status, 403, JSON.stringify(r)); }
async function submit(user = 'a', extra = {}) {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/submitDiscoveryInteraction`, {
    method: 'POST', headers: {'Content-Type': 'application/json',
      ...(user ? {Authorization: `Bearer ${tokens[user] ?? user}`} : {})},
    body: JSON.stringify({data: {fromUid: user, toUid: user === 'b' ? 'a' : 'b', type: 'like', ...extra}})});
  return {status: r.status, ...await r.json()};
}
const forbidden = promise => assert.rejects(promise, e => e.code === 'permission-denied');
async function interests() {
  for (const [fromUid, toUid] of [['a', 'b'], ['b', 'a']])
    await db.doc(`interactions/${fromUid}_${toUid}`).set({fromUid, toUid, type: 'like',
      createdAt: Timestamp.now(), updatedAt: Timestamp.now()});
}
async function ready() {
  await interests();
  ok(await call('createNormalMatch'));
  ok(await call('createNormalConversation'));
}
// A message goes together with its count; each one here starts a new minute.
async function count(batch, user, id) {
  await db.doc(`messageRates/${user}`).delete();
  batch.set(doc(clients[user].db, `messageRates/${user}`), {since: serverTimestamp(), count: 1, message: `a_b/${id}`});
}
async function message(user, id = 'm', text = 'Hello', overrides = {}) {
  const batch = writeBatch(clients[user].db);
  await count(batch, user, id);
  batch.set(doc(clients[user].db, `conversations/a_b/messages/${id}`), {
    messageId: id, conversationId: 'a_b', senderUid: user, text,
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...overrides});
  return batch.commit();
}
function messages(user, count = 30) {
  return query(collection(clients[user].db, 'conversations/a_b/messages'), orderBy('createdAt', 'desc'), limit(count));
}
async function readAuthorized(user) {
  // An active SDK target can reuse a previously delivered query snapshot.
  // The repository checks this separate server-only parent before pagination.
  await getDocFromServer(doc(clients[user].db, 'conversations/a_b'));
  return getDocs(messages(user));
}
// Exercise the rules-protected parent authorization used by the Dart repository,
// in addition to message rules. Never use an Admin read for this guard.
function watchAuthorized(user, onData, onError) {
  let stopped = false, checking = false;
  const check = () => getDocFromServer(doc(clients[user].db, 'conversations/a_b'));
  const fail = error => {
    if (stopped) return;
    stopped = true; clearInterval(timer); stop(); onError(error);
  };
  const stop = onSnapshot(messages(user), {includeMetadataChanges: true}, async snapshot => {
    try { await check(); if (!stopped) onData(snapshot); } catch (e) { fail(e); }
  }, fail);
  const timer = setInterval(async () => {
    if (stopped || checking) return;
    checking = true;
    try { await check(); } catch (e) { fail(e); } finally { checking = false; }
  }, 5000);
  return () => { stopped = true; clearInterval(timer); stop(); };
}
before(async () => {
  for (const uid of ['a', 'b', 'x']) {
    try { await auth.createUser({uid, email: `${uid}@test.invalid`, password: 'EmulatorPass123!'}); }
    catch (e) { if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(e.code)) throw e; }
    const app = initializeApp({projectId: project, apiKey: 'demo-key'}, `normal-${uid}`);
    const userAuth = getAuth(app);
    connectAuthEmulator(userAuth, `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`, {disableWarnings: true});
    await signInWithEmailAndPassword(userAuth, `${uid}@test.invalid`, 'EmulatorPass123!');
    tokens[uid] = await userAuth.currentUser.getIdToken();
    clients[uid] = {app};
  }
});
beforeEach(async () => {
  // The wipe below bypasses the SDK, whose cache would otherwise carry the
  // previous test's messages into this one and stall its listeners.
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST.split(':');
  for (const client of Object.values(clients)) {
    if (client.db) await terminate(client.db);
    client.db = getFirestore(client.app);
    connectFirestoreEmulator(client.db, host, Number(port));
  }
  await wipe();
  await db.doc('serverSecurity/normalChat').set({canonicalBlocksReady: true});
  for (const uid of ['a', 'b', 'x']) await db.doc(`profiles/${uid}`).set({uid, birthDate: Timestamp.fromDate(new Date(Date.UTC(1995, 0, 1)))});
  for (const uid of ['a', 'b', 'x']) await db.doc(`publicProfiles/${uid}`).set({uid, discoveryEnabled: true, age: 30});
  // The open chat exists only after the mutual reveal.
  await db.doc('discoverySessions/a_b').set({userAUid: 'a', userBUid: 'b', status: 'revealed',
    questionIds: ['character_001', 'lifestyle_001', 'connection_001'], currentQuestionIndex: 2,
    userAWantsReveal: true, userBWantsReveal: true, createdAt: Timestamp.now(), updatedAt: Timestamp.now()});
});
after(async () => {
  for (const c of Object.values(clients)) { await terminate(c.db); await deleteApp(c.app); }
  await adminApp.deleteApp(admin);
});

test('unauthenticated, forged token and foreign pair operations are rejected', async () => {
  for (const name of ['createNormalMatch', 'createNormalConversation']) {
    for (const user of [null, 'forged.token.invalid']) assert.equal((await call(name, user)).status, 401);
    denied(await call(name, 'x'));
    denied(await call(name, 'a', {userAUid: 'b', userBUid: 'x'}));
    assert.equal((await call(name, 'a', {actorUid: 'x'})).status, 400);
    assert.equal((await call(name, 'a', {status: 'active'})).status, 400);
  }
});
test('one-sided or forged interest cannot create a Match', async () => {
  assert.deepEqual(ok(await call('createNormalMatch')), {match: null});
  await db.doc('interactions/a_b').set({fromUid: 'a', toUid: 'b', type: 'like'});
  assert.deepEqual(ok(await call('createNormalMatch')), {match: null});
  await db.doc('interactions/b_a').set({fromUid: 'x', toUid: 'a', type: 'like'});
  assert.deepEqual(ok(await call('createNormalMatch')), {match: null});
  assert.equal((await db.collection('matches').get()).size, 0);
});

test('interaction callable persists one-sided interest without Match and reciprocal interest creates it', async () => {
  assert.deepEqual(ok(await submit()), {match: null});
  assert.equal((await db.collection('matches').get()).size, 0);
  const own = await db.doc('interactions/a_b').get();
  assert.equal(own.data().fromUid, 'a');
  const result = ok(await submit('b')).match;
  assert.equal(result.id, 'a_b');
  assert.equal((await db.collection('matches').get()).size, 1);
  assert.deepEqual(ok(await submit('b')), {match: null});
  assert.equal((await db.doc('interactions/a_b').get()).data().createdAt.toMillis(), own.data().createdAt.toMillis());
  ok(await call('createNormalConversation'));
  await message('a');
});

test('interaction callable denies both block directions without writing interest', async () => {
  for (const [from, to] of [['a','b'], ['b','a']]) {
    await db.doc(`blocks/${from}_${to}`).set({blockerUid: from, blockedUid: to});
    denied(await submit());
    assert.equal((await db.doc('interactions/a_b').get()).exists, false);
    assert.equal((await db.collection('matches').get()).size, 0);
    await forbidden(getDocFromServer(doc(clients[from === 'a' ? 'b' : 'a'].db, `blocks/${from}_${to}`)));
    await db.doc(`blocks/${from}_${to}`).delete();
  }
});

test('interaction callable requires authenticated actor and validates payload', async () => {
  assert.equal((await submit(null)).status, 401);
  denied(await submit('x', {fromUid: 'a'}));
  assert.equal((await submit('a', {toUid: 'a'})).status, 400);
  assert.equal((await submit('a', {type: 'specialInterest'})).status, 400);
  assert.equal((await submit('a', {matchId: 'a_b'})).status, 400);
  assert.equal((await db.collection('interactions').get()).size, 0);
  await forbidden(setDoc(doc(clients.a.db, 'matches/a_b'), {userAUid: 'a', userBUid: 'b', status: 'active'}));
});

test('concurrent reciprocal and repeated interactions create one canonical Match', async () => {
  const results = await Promise.all(Array.from({length: 6}, (_, i) => submit(i % 2 ? 'a' : 'b')));
  results.forEach(ok);
  assert.equal((await db.collection('matches').get()).size, 1);
  assert.equal((await db.collection('interactions').get()).size, 2);
  assert.equal(results.filter(r => r.result.match !== null).length, 1);
});

test('pass is saved without Match and legacy blocks invalidate audit before any write', async () => {
  assert.deepEqual(ok(await submit('a', {type: 'pass'})), {match: null});
  assert.deepEqual(ok(await submit('b')), {match: null});
  assert.equal((await db.collection('matches').get()).size, 0);
  await db.doc('blocks/legacy').set({blockerUid: 'b', blockedUid: 'a'});
  denied(await submit());
  assert.equal((await db.doc('interactions/a_b').get()).data().type, 'pass');
  assert.equal((await db.doc('serverSecurity/normalChat').get()).data().canonicalBlocksReady, false);
});

test('interaction callable fails closed when canonical block audit is absent', async () => {
  await db.doc('serverSecurity/normalChat').delete();
  denied(await submit());
  assert.equal((await db.collection('interactions').get()).size, 0);
});

test('open participant snapshot lists detect callable Match without restart and preserve block authorization', async () => {
  const lists = new Map(), errors = [];
  const stops = ['userAUid', 'userBUid'].map(field => onSnapshot(
    query(collection(clients.a.db, 'matches'), where(field, '==', 'a'), where('status', '==', 'active')),
    {includeMetadataChanges: true}, snapshot => {
      if (!snapshot.metadata.fromCache) lists.set(field, snapshot.docs.map(d => d.id));
    }, e => errors.push(e)));
  const wait = async predicate => {
    const end = Date.now() + 10000;
    while (!predicate() && Date.now() < end) await new Promise(r => setTimeout(r, 25));
    assert.ok(predicate(), 'Match snapshot condition timed out');
    assert.deepEqual(errors, []);
  };
  try {
    await wait(() => lists.size === 2);
    assert.deepEqual([...lists.values()].flat(), []);
    ok(await submit('a'));
    assert.deepEqual([...lists.values()].flat(), []);
    ok(await submit('b'));
    await wait(() => [...new Set([...lists.values()].flat())].includes('a_b'));
    assert.deepEqual([...new Set([...lists.values()].flat())], ['a_b']);
    await forbidden(getDocs(query(collection(clients.x.db, 'matches'), where('userAUid', '==', 'a'), where('status', '==', 'active'))));
    await forbidden(getDocFromServer(doc(clients.x.db, 'matches/a_b')));
    ok(await call('createNormalConversation'));
    ok(await call('startDiscoverySession'));
    await setDoc(doc(clients.b.db, 'blocks/b_a'), {blockerUid: 'b', blockedUid: 'a', createdAt: serverTimestamp()});
    denied(await call('createNormalConversation'));
    denied(await call('startDiscoverySession'));
    await forbidden(getDocFromServer(doc(clients.a.db, 'blocks/b_a')));
    await forbidden(getDocFromServer(doc(clients.a.db, 'conversations/a_b')));
    // Existing rules permit own Match metadata; a list is never Chat/reveal consent.
    await db.doc('matches/a_b').update({status: 'closed'});
    await wait(() => [...lists.values()].flat().length === 0);
  } finally { stops.forEach(stop => stop()); }
});
test('without mutual interest the Match operation cannot probe reverse block status', async () => {
  const normal = ok(await call('createNormalMatch'));
  await db.doc('blocks/b_a').set({blockerUid: 'b', blockedUid: 'a'});
  assert.deepEqual(ok(await call('createNormalMatch')), normal);
  await db.doc('interactions/a_b').set({fromUid: 'a', toUid: 'b', type: 'like'});
  assert.deepEqual(ok(await call('createNormalMatch')), normal);
  assert.equal((await db.collection('matches').get()).size, 0);
});
test('mutual interest concurrently creates/reuses exactly one canonical Match', async () => {
  await interests();
  const results = await Promise.all(Array.from({length: 6}, (_, i) => call('createNormalMatch', i % 2 ? 'a' : 'b', i % 2 ? {} : {userAUid: 'b', userBUid: 'a'})));
  const first = ok(results[0]).match;
  results.forEach(r => assert.deepEqual(ok(r).match, first));
  assert.equal(first.id, 'a_b');
  assert.equal((await db.collection('matches').get()).size, 1);
});
test('Conversation needs active canonical Match and reciprocal authoritative interests', async () => {
  denied(await call('createNormalConversation'));
  await interests(); denied(await call('createNormalConversation'));
  const ref = db.doc('matches/a_b');
  for (const bad of [
    {userAUid: 'a', userBUid: 'b', status: 'closed'},
    {userAUid: 'a', userBUid: 'x', status: 'active'},
    {userAUid: 'b', userBUid: 'a', status: 'active'}]) {
    await ref.set(bad); denied(await call('createNormalConversation'));
    denied(await call('createNormalMatch'));
  }
  await ref.set({userAUid: 'a', userBUid: 'b', status: 'active'});
  await db.doc('interactions/b_a').delete();
  denied(await call('createNormalConversation'));
});
test('Conversation stays closed until the mutual reveal', async () => {
  await interests(); ok(await call('createNormalMatch'));
  for (const status of ['questions', 'hiddenChat', 'closed']) {
    await db.doc('discoverySessions/a_b').update({status});
    denied(await call('createNormalConversation'));
  }
  await db.doc('discoverySessions/a_b').delete();
  denied(await call('createNormalConversation'));
  assert.equal((await db.collection('conversations').get()).size, 0);
});
test('interest in a deleted or made-up account is refused', async () => {
  await db.doc('publicProfiles/b').delete();
  denied(await submit('a'));
  assert.equal((await db.collection('interactions').get()).size, 0);
});
test('concurrent Conversation calls preserve deterministic ID and existing history', async () => {
  await interests(); ok(await call('createNormalMatch'));
  const results = await Promise.all(Array.from({length: 6}, (_, i) => call('createNormalConversation', i % 2 ? 'a' : 'b')));
  const first = ok(results[0]).conversation;
  results.forEach(r => assert.deepEqual(ok(r).conversation, first));
  assert.equal((await db.collection('conversations').get()).size, 1);
  await message('a');
  assert.deepEqual(ok(await call('createNormalConversation', 'b')).conversation, first);
  assert.equal((await db.collection('conversations/a_b/messages').get()).size, 1);
});
test('forged Conversation participants/reference and direct creation cannot gain access', async () => {
  await ready();
  for (const path of ['matches/a_b', 'matches/forged', 'conversations/a_b', 'conversations/forged'])
    await forbidden(setDoc(doc(clients.a.db, path), {userAUid: 'a', userBUid: 'b', matchId: 'a_b', status: 'active'}));
  for (const bad of [{userAUid: 'a', userBUid: 'x', matchId: 'a_b'}, {userAUid: 'a', userBUid: 'b', matchId: 'a_x'}]) {
    await db.doc('conversations/a_b').set(bad);
    denied(await call('createNormalConversation'));
    await forbidden(message('a'));
    await forbidden(getDocs(messages('a')));
  }
});
for (const [blockerUid, blockedUid] of [['a', 'b'], ['b', 'a']]) {
  test(`block ${blockerUid}→${blockedUid} denies create/reuse/read/write; private list stays private`, async () => {
    await interests();
    const ref = db.doc(`blocks/${blockerUid}_${blockedUid}`);
    await ref.set({blockerUid, blockedUid});
    denied(await call('createNormalMatch')); denied(await call('createNormalConversation'));
    await ref.delete(); await ready(); await message('a');
    await ref.set({blockerUid, blockedUid});
    for (const user of ['a', 'b']) {
      denied(await call('createNormalMatch', user)); denied(await call('createNormalConversation', user));
      await forbidden(getDocs(messages(user))); await forbidden(message(user, `blocked-${user}`));
      await forbidden(getDocFromServer(doc(clients[user].db, 'conversations/a_b')));
    }
    await forbidden(getDocFromServer(doc(clients[blockedUid].db, ref.path)));
    await forbidden(getDocs(query(collection(clients[blockedUid].db, 'blocks'))));
  });
}
test('a message needs its own count, twenty a minute, and a new minute from the server', async () => {
  await ready();
  const rate = data => ({since: serverTimestamp(), count: 1, ...data});
  const send = (id, count, extra = []) => {
    const batch = writeBatch(clients.a.db);
    if (count) batch.set(doc(clients.a.db, 'messageRates/a'), count);
    for (const one of [id, ...extra]) batch.set(doc(clients.a.db, `conversations/a_b/messages/${one}`), {messageId: one,
      conversationId: 'a_b', senderUid: 'a', text: 'Hello', createdAt: serverTimestamp(), updatedAt: serverTimestamp()});
    return batch.commit();
  };
  await forbidden(send('m1'));
  await forbidden(send('m1', rate({message: 'a_b/other'})));
  await forbidden(send('m1', rate({message: 'a_b/m1'}), ['m2']));
  await forbidden(send('m1', rate({count: 0, message: 'a_b/m1'})));
  await forbidden(send('m1', rate({since: new Date(0), message: 'a_b/m1'})));
  await send('m1', rate({message: 'a_b/m1'}));
  await forbidden(send('m2'));
  const since = (await db.doc('messageRates/a').get()).data().since;
  const {Timestamp: ClientTime} = require('firebase/firestore');
  const same = new ClientTime(since.seconds, since.nanoseconds);
  await forbidden(send('m2', rate({message: 'a_b/m2'})));
  await forbidden(send('m2', {since: same, count: 1, message: 'a_b/m2'}));
  for (let i = 2; i <= 20; i++) await send(`m${i}`, {since: same, count: i, message: `a_b/m${i}`});
  await forbidden(send('m21', {since: same, count: 21, message: 'a_b/m21'}));
  await forbidden(send('m21', rate({message: 'a_b/m21'})));
  await forbidden(deleteDoc(doc(clients.a.db, 'messageRates/a')));
  await forbidden(getDocFromServer(doc(clients.b.db, 'messageRates/a')));
  await forbidden(setDoc(doc(clients.b.db, 'messageRates/a'), rate({message: 'x'})));
  await db.doc('messageRates/a').update({since: Timestamp.fromMillis(Date.now() - 61000)});
  await send('m21', rate({message: 'a_b/m21'}));
  assert.equal((await db.collection('conversations/a_b/messages').get()).size, 21);
});
test('participants read/write; third party cannot read/write or spoof sender', async () => {
  await ready(); await message('a', 'a-msg'); await message('b', 'b-msg');
  for (const user of ['a', 'b']) assert.equal((await getDocs(messages(user))).size, 2);
  await forbidden(getDocs(messages('x'))); await forbidden(message('x'));
  await forbidden(message('a', 'spoof', 'hello', {senderUid: 'b'}));
  await forbidden(message('a', 'foreign', 'hello', {conversationId: 'a_x'}));
});
test('invalid fields, whitespace, size, timestamps and all message mutations are denied', async () => {
  await ready();
  for (const text of ['', '   ', '\n\t', '\u00a0\u3000', 'x'.repeat(1001)]) await forbidden(message('a', 'bad', text));
  for (const extra of [{messageId: 'wrong'}, {unexpected: true}, {createdAt: new Date(0)}, {updatedAt: new Date(0)}, {text: 10}])
    await forbidden(message('a', 'bad', 'hello', extra));
  await message('a', 'valid', 'x'.repeat(1000));
  const ref = doc(clients.a.db, 'conversations/a_b/messages/valid');
  await forbidden(updateDoc(ref, {text: 'edited'})); await forbidden(deleteDoc(ref));
});
for (const revoke of ['block', 'interest']) test(`atomic ${revoke} plus message cannot bypass authorization`, async () => {
  await ready();
  const batch = writeBatch(clients.a.db);
  if (revoke === 'block') batch.set(doc(clients.a.db, 'blocks/a_b'), {
    blockerUid: 'a', blockedUid: 'b', createdAt: serverTimestamp()});
  else batch.update(doc(clients.a.db, 'interactions/a_b'), {type: 'pass'});
  await count(batch, 'a', 'atomic');
  batch.set(doc(clients.a.db, 'conversations/a_b/messages/atomic'), {
    messageId: 'atomic', conversationId: 'a_b', senderUid: 'a', text: 'Must not commit',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp()});
  await forbidden(batch.commit());
  assert.equal((await db.doc('conversations/a_b/messages/atomic').get()).exists, false);
  // Prove that the revocation itself is valid: only combining it with a message
  // is rejected, rather than an unrelated malformed-fixture rule failure.
  if (revoke === 'block') await setDoc(doc(clients.a.db, 'blocks/a_b'), {
    blockerUid: 'a', blockedUid: 'b', createdAt: serverTimestamp()});
  else await updateDoc(doc(clients.a.db, 'interactions/a_b'), {type: 'pass'});
});
test('actual client SDK newest-first pagination and realtime work under rules', {timeout: 30000}, async () => {
  await ready();
  for (const id of ['first', 'second', 'third']) await message('a', id, id);
  const first = await getDocs(messages('b', 2));
  assert.deepEqual(first.docs.map(d => d.id), ['third', 'second']);
  const next = await getDocs(query(messages('b', 2), startAfter(first.docs.at(-1))));
  assert.deepEqual(next.docs.map(d => d.id), ['first']);
  let stop;
  const delivered = new Promise((resolve, reject) => {
    stop = onSnapshot(messages('b'), snapshot => {
      if (snapshot.docs.some(d => d.id === 'live')) resolve(snapshot);
    }, reject);
  });
  try { await message('a', 'live'); assert.equal((await delivered).docs[0].id, 'live'); }
  finally { stop(); }
});
test('active listeners cannot deliver new messages after a block', {timeout: 30000}, async () => {
  await ready(); await message('a');
  let stop, firstResolve;
  const first = new Promise(resolve => { firstResolve = resolve; });
  const failure = new Promise(resolve => {
    stop = watchAuthorized('b', snapshot => {
      if (snapshot.docs.some(d => d.id === 'after-block'))
        resolve({code: 'EXPOSED_BLOCKED_MESSAGE'});
      if (!snapshot.metadata.fromCache && snapshot.size === 1) firstResolve(snapshot);
    }, resolve);
  });
  try {
    await first;
    await db.doc('blocks/a_b').set({blockerUid: 'a', blockedUid: 'b'});
    await forbidden(message('a', 'client-blocked'));
    await forbidden(readAuthorized('b'));
    // This Emulator does not emit an idle listener error solely for a changed
    // rules dependency. Trigger a query event and verify it cannot release data.
    // Admin fixture writes bypass rules; the receiving listener does not.
    await db.doc('conversations/a_b/messages/after-block').set({
      messageId: 'after-block', conversationId: 'a_b', senderUid: 'a',
      text: 'Must never be delivered', createdAt: Timestamp.now(), updatedAt: Timestamp.now()});
    assert.equal((await failure).code, 'permission-denied');
  } finally { stop(); }
});
test('idle repository authorization guard revokes access after a block', {timeout: 30000}, async () => {
  await ready(); await message('a');
  let stop, firstResolve;
  const first = new Promise(resolve => { firstResolve = resolve; });
  const failure = new Promise(resolve => {
    stop = watchAuthorized('b', snapshot => {
      if (!snapshot.metadata.fromCache && snapshot.size === 1) firstResolve();
    }, resolve);
  });
  try {
    await first;
    await db.doc('blocks/b_a').set({blockerUid: 'b', blockedUid: 'a'});
    assert.equal((await failure).code, 'permission-denied');
  } finally { stop(); }
});
test('inactive Match and withdrawn/forged interests revoke message access without deleting history', async () => {
  await ready(); await message('a');
  await db.doc('matches/a_b').update({status: 'closed'});
  await forbidden(getDocs(messages('b'))); await forbidden(message('a', 'new'));
  await db.doc('matches/a_b').update({status: 'active'});
  await db.doc('interactions/b_a').update({type: 'pass'});
  await forbidden(getDocs(messages('a')));
  assert.equal((await db.collection('conversations/a_b/messages').get()).size, 1);
});
test('missing audit gate fails closed; legacy blocks are never ignored by creation', async () => {
  await ready(); await message('a');
  await db.doc('serverSecurity/normalChat').delete();
  await db.doc('blocks/legacy-random-id').set({blockerUid: 'b', blockedUid: 'a'});
  denied(await call('createNormalMatch')); denied(await call('createNormalConversation'));
  await forbidden(getDocs(messages('a')));
  await forbidden(setDoc(doc(clients.a.db, 'serverSecurity/normalChat'), {canonicalBlocksReady: true}));
  // Even an accidentally premature gate cannot bypass the server legacy check.
  await db.doc('serverSecurity/normalChat').set({canonicalBlocksReady: true});
  denied(await call('createNormalMatch')); denied(await call('createNormalConversation'));
  assert.equal((await db.doc('serverSecurity/normalChat').get()).data().canonicalBlocksReady, false);
  await forbidden(getDocs(messages('a')));
});
