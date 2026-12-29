'use strict';
const {before, beforeEach, after, test} = require('node:test');
const assert = require('node:assert/strict');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) throw Error('Demo emulators required');
const wipe = require('./wipe');
const {currentAge} = require('../age');
const admin = initializeApp({projectId: project}), db = getFirestore(admin), auth = getAuth(admin), tokens = {};
const post = async (url, body, token) => {
  const r = await fetch(url, {method: 'POST', headers: {'Content-Type': 'application/json', ...(token ? {Authorization: `Bearer ${token}`} : {})}, body: JSON.stringify(body)});
  return {status: r.status, ...await r.json()};
};
const call = (name, data = {}, user = 'a') => post(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {data}, tokens[user]);
const ok = r => { assert.equal(r.status, 200, JSON.stringify(r)); return r.result; };
const refused = (r, reason) => assert.equal(r.error?.details?.reason, reason, JSON.stringify(r));
const now = new Date();
// The date someone was born who turns `years` in `days` days.
const born = (years, days = 0) => new Date(Date.UTC(now.getUTCFullYear() - years, now.getUTCMonth(), now.getUTCDate() + days));
const day = date => date.toISOString().slice(0, 10);
const standing = async () => (await db.doc('standing/a').get()).data();
before(async () => {
  for (const uid of ['a', 'boss']) {
    const email = `${uid}@test.invalid`;
    await auth.deleteUser(uid).catch(() => {});
    await auth.createUser({uid, email, emailVerified: true, password: 'EmulatorPass123!'});
    tokens[uid] = (await post(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
      {email, password: 'EmulatorPass123!', returnSecureToken: true})).idToken;
  }
  await auth.setCustomUserClaims('boss', {admin: true});
});
beforeEach(async () => {
  await wipe();
  await db.doc('serverSecurity/normalChat').set({canonicalBlocksReady: true});
  await db.doc('profiles/b').set({uid: 'b', birthDate: Timestamp.fromDate(born(30))});
  await db.doc('publicProfiles/b').set({uid: 'b', age: 30, discoveryEnabled: true});
});
after(() => deleteApp(admin));

test('the age follows the birthday, not the number that was sent', () => {
  const of = (birth, today) => currentAge({age: 40, birthDate: Timestamp.fromDate(new Date(birth))}, 40, new Date(today));
  assert.deepEqual([of('2008-12-15', '2026-12-14'), of('2008-12-15', '2026-12-15'), of('2008-02-29', '2026-02-28'), of('2008-02-29', '2026-03-01')], [17, 18, 17, 18]);
  assert.equal(currentAge({}, null), null);
});
test('without an adult birth date nobody meets people', async () => {
  const tries = async () => {
    for (const data of [{limit: 10}, {uids: ['b']}]) assert.deepEqual(ok(await call('getAnonymousProfiles', data)).profiles, []);
    refused(await call('submitDiscoveryInteraction', {fromUid: 'a', toUid: 'b', type: 'like'}), 'incomplete');
    refused(await call('getDiscoveryPhoto', {uid: 'b'}), 'incomplete');
    refused(await call('getIncomingInterests'), 'incomplete');
  };
  await tries();
  await db.doc('profiles/a').set({uid: 'a', age: 30}); await tries();
  await db.doc('profiles/a').update({birthDate: Timestamp.fromDate(born(18, 1))}); await tries();
  await db.doc('profiles/a').update({birthDate: Timestamp.fromDate(born(18))});
  assert.equal(ok(await call('getAnonymousProfiles', {limit: 10})).profiles.length, 1);
  ok(await call('submitDiscoveryInteraction', {fromUid: 'a', toUid: 'b', type: 'like'}));
});
test('someone under 18 is kept out until that birthday and cannot try another date', async () => {
  assert.deepEqual(ok(await call('declareBirthDate', {birthDate: day(born(18))})), {adult: true});
  assert.equal(await standing(), undefined);
  assert.deepEqual(ok(await call('declareBirthDate', {birthDate: day(born(16, 3))})), {adult: false});
  const {until, at, ...rest} = await standing();
  assert.deepEqual(rest, {status: 'suspended', reason: 'underage', seen: false, declared: true});
  assert.equal(day(until.toDate()), day(born(-2, 3)));
  refused(await call('declareBirthDate', {birthDate: '1990-01-01'}), 'restricted');
  // It is no decision of the team, but the team can correct a slip.
  assert.deepEqual(ok(await call('getRestricted', {}, 'boss')).items, []);
  ok(await call('liftRestriction', {uid: 'a'}, 'boss'));
  assert.deepEqual(ok(await call('declareBirthDate', {birthDate: '1990-01-01'})), {adult: true});
});
test('a recorded birth date is final and nonsense is refused', async () => {
  for (const birthDate of [undefined, 7, '', '2001-02-30', '2001-13-01', '1890-01-01', '0001-01-01', day(born(-1))])
    assert.equal((await call('declareBirthDate', {birthDate})).status, 400, String(birthDate));
  assert.equal((await call('declareBirthDate', {birthDate: '1990-01-01'}, 'nobody')).status, 401);
  await db.doc('profiles/a').set({uid: 'a', birthDate: Timestamp.fromDate(born(30))});
  refused(await call('declareBirthDate', {birthDate: day(born(16))}), 'changed');
  assert.equal(await standing(), undefined);
});
