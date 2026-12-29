'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const wipe = require('./wipe');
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

const forever = 253370764800000;
const own = async uid => ok(await call('getMembership', {}, uid));
const plain = uid => call('getReport', {uid});

test('only an administrator finds or changes members', async () => {
  const each = async (user, code) => {
    for (const [name, data] of [['findMembers', {query: 'Bu'}], ['removePhoto', {uid: 'b', sha: 'a'.repeat(64)}], ['clearTexts', {uid: 'b'}],
      ['grantMember', {uid: 'b', plan: 'deluxe'}], ['eraseMember', {uid: 'b'}]]) assert.equal((await call(name, data, user)).status, code, name);
  };
  await each('a', 403); await each('b', 403); await each(null, 401);
  await setAdmin(auth, 'boss', false);
  await each('boss', 403);
  assert.equal((await db.doc('profiles/b').get()).data().bio, 'Burak bio');
  assert.equal((await own('b')).plan, 'free');
});
test('a member is found by the start of the name, the address or the id', async () => {
  await person('i', 'İpek');
  const find = async query => ok(await call('findMembers', {query})).items.map(i => i.uid);
  assert.deepEqual([await find('bur'), await find('Burak'), await find('ipek'), await find(' b@test.invalid '), await find('yok'), await find('yok@test.invalid')],
    [['b'], ['b'], ['i'], ['b'], [], []]);
  assert.equal((await call('findMembers', {query: 'b'})).status, 400);
  await db.doc('standing/b').set({status: 'closed', reason: 'scam', until: Timestamp.fromMillis(forever)});
  assert.deepEqual(ok(await call('findMembers', {query: 'bur'})).items, [{uid: 'b', name: 'Burak', age: 30, city: null, restricted: true}]);
});
test('an administrator may act without a report', async () => {
  assert.deepEqual([ok(await plain('b')).reports, ok(await plain('b')).email], [[], 'b@test.invalid']);
  ok(await decide('b', 'suspend', [], {reason: 'other', days: 1}));
  assert.equal((await standing('b')).status, 'suspended');
  refused(await call('getMembership', {}, 'b'), 'restricted');
});
test('a removed photo is hidden, and only the one that was on the screen', async () => {
  const save = async (name, color) => getStorage(admin).bucket().file(`users/b/${name}.jpg`).save(
    await sharp({create: {width: 60, height: 80, channels: 3, background: color}}).jpeg().toBuffer(), {metadata: {contentType: 'image/jpeg'}});
  await save('1', 'red'); await save('2', 'blue');
  await db.doc('profiles/b').update({photoUrls: ['1', '2'].map(name => `gs://${project}.appspot.com/users/b/${name}.jpg`)});
  const {photos} = ok(await plain('b'));
  assert.deepEqual(photos.map(p => p.removed), [false, false]);
  ok(await call('removePhoto', {uid: 'b', sha: photos[1].sha}));
  assert.deepEqual(ok(await plain('b')).photos.map(p => p.removed), [false, true]);
  refused(await call('removePhoto', {uid: 'b', sha: photos[1].sha}), 'changed');
  refused(await call('removePhoto', {uid: 'a', sha: photos[0].sha}), 'changed');
  assert.equal(ok(await call('getPhotoChecks', {}, 'b')).checks[1], 'rejected');
});
test('texts are cleared everywhere, the rest of the profile stays', async () => {
  await db.doc('profiles/b').update({sentence: 'x', personalAnswer: 'y'});
  await db.doc('publicProfiles/b').update({sentence: 'x', bio: 'z'});
  ok(await call('clearTexts', {uid: 'b'}));
  const [profile, card] = (await db.getAll(db.doc('profiles/b'), db.doc('publicProfiles/b'))).map(d => d.data());
  assert.deepEqual(['bio', 'sentence', 'personalAnswer'].filter(k => k in profile || k in card), []);
  assert.deepEqual([profile.displayName, card.discoveryEnabled], ['Burak', true]);
});
test('plans and extras reach the member, also the administrator’s own account', async () => {
  await person('boss', 'Patron');
  ok(await call('grantMember', {uid: 'boss', plan: 'deluxe'}));
  ok(await call('grantMember', {uid: 'boss', specials: 1000, boosts: 1000}));
  const mine = await own('boss');
  assert.deepEqual([mine.plan, mine.swipeLimit, mine.extraSpecials, mine.boosts], ['deluxe', null, 1000, 1001]);
  assert.deepEqual([ok(await plain('boss')).plan, ok(await plain('boss')).planUntil], ['deluxe', null]);
  ok(await call('grantMember', {uid: 'b', plan: 'basic', days: 30, swipes: 5}));
  ok(await call('grantMember', {uid: 'b', swipes: 5}));
  const shown = ok(await plain('b'));
  assert.deepEqual([shown.plan, shown.extras], ['basic', {swipes: 10, specials: 0, boosts: 0}]);
  assert.ok(Math.abs(shown.planUntil - Date.now() - 30 * 86400000) < 60000);
  ok(await call('grantMember', {uid: 'b', plan: 'free'}));
  assert.equal((await own('b')).plan, 'free');
  for (const data of [{}, {plan: 'gold'}, {plan: 'basic', days: 3}, {days: 30}, {plan: 'free', days: 30}, {swipes: -1}, {boosts: 1001}, {specials: 1.5}])
    assert.equal((await call('grantMember', {uid: 'b', ...data})).status, 400, JSON.stringify(data));
  refused(await call('grantMember', {uid: 'nobody', plan: 'deluxe'}), 'changed');
});
test('an erased member is gone with everything; the decision and the closed address stay', async t => {
  t.after(() => signUp('b'));
  await report('r1', 'a', 'b', 'scam'); await report('r2', 'a', 'b', 'spam');
  ok(await decide('b', 'close', ['r1'], {reason: 'scam'}));
  ok(await call('eraseMember', {uid: 'b'}));
  const gone = await db.getAll(...['profiles/b', 'publicProfiles/b', 'matches/a_b', 'interactions/a_b'].map(path => db.doc(path)));
  assert.deepEqual(gone.map(d => d.exists), [false, false, false, false]);
  await assert.rejects(auth.getUser('b'), {code: 'auth/user-not-found'});
  assert.deepEqual([await status('r2'), (await db.collection('barred').get()).size], ['resolved', 1]);
  assert.deepEqual((await db.collection('moderation').get()).docs.map(d => d.data().action).sort(), ['close', 'erase']);
});
test('no administrator can be erased here', async () => {
  refused(await call('eraseMember', {uid: 'boss'}), 'administrator');
  await setAdmin(auth, 'a', true);
  refused(await call('eraseMember', {uid: 'a'}), 'administrator');
  await setAdmin(auth, 'a', false);
  assert.ok((await db.doc('profiles/a').get()).exists);
});
