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
const HOUR = 3600000, ago = ms => Timestamp.fromMillis(Date.now() - ms), ahead = ms => ago(-ms);
let token;
async function call(name, data = {}) {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/${name}`, {method: 'POST',
    headers: {'Content-Type': 'application/json', ...(token ? {Authorization: `Bearer ${token}`} : {})},
    body: JSON.stringify({data})});
  return {status: r.status, ...await r.json()};
}
const state = async () => (await call('getMembership')).result;
const answer = (toUid, type = 'pass') => call('submitDiscoveryInteraction', {fromUid: 'a', toUid, type,
  ...(type === 'specialInterest' ? {specialInterestReason: 'humor'} : {})});
const plan = (name, expiresAt = ahead(HOUR)) => db.doc('memberships/a').set({plan: name, expiresAt});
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
  await db.doc('serverSecurity/normalChat').set({canonicalBlocksReady: true});
  for (let i = 0; i < 25; i++) await db.doc(`publicProfiles/p${i}`).set({uid: `p${i}`, discoveryEnabled: true, age: 30});
});
after(() => deleteApp(admin));

test('twenty free answers, then a twelve hour pause that starts with the last one', async () => {
  assert.deepEqual(await state(), {plan: 'free', swipeLimit: 20, swipesLeft: 20, refreshInMs: null, specialLimit: 0, specialLeft: 0,
    extraSwipes: 0, extraSpecials: 0, boosts: 0, boostInMs: null});
  for (let i = 0; i < 20; i++) assert.equal((await answer(`p${i}`, i % 2 ? 'like' : 'pass')).status, 200);
  const s = await state();
  assert.equal(s.swipesLeft, 0);
  assert.ok(s.refreshInMs > 11.9 * HOUR && s.refreshInMs <= 12 * HOUR);
  const refused = await answer('p20');
  assert.equal(refused.status, 429);
  assert.equal(refused.error.details.reason, 'swipeLimit');
  assert.ok(refused.error.details.refreshInMs > 11.9 * HOUR);
  assert.equal((await db.doc('interactions/a_p20').get()).exists, false);
  // Repeating an answer that arrived is not a new swipe.
  assert.equal((await answer('p0')).status, 200);
});
test('the allowance returns after the pause and after a day', async () => {
  await db.doc('swipeQuotas/a').set({used: 20, since: ago(13 * HOUR), refreshAt: ago(1000)});
  assert.equal((await state()).swipesLeft, 20);
  assert.equal((await answer('p1')).status, 200);
  assert.equal((await state()).swipesLeft, 19);
  await db.doc('swipeQuotas/a').set({used: 7, since: ago(2 * HOUR)});
  assert.equal((await state()).swipesLeft, 13);
  await db.doc('swipeQuotas/a').set({used: 7, since: ago(25 * HOUR)});
  assert.equal((await state()).swipesLeft, 20);
});
test('two answers at once cannot share the last swipe', async () => {
  await db.doc('swipeQuotas/a').set({used: 19, since: ago(HOUR)});
  const codes = (await Promise.all([answer('p1'), answer('p2'), answer('p3')])).map(r => r.status).sort();
  assert.deepEqual(codes, [200, 429, 429]);
});
test('paid plans have no swipe limit; an expired one does', async () => {
  await db.doc('swipeQuotas/a').set({used: 20, since: ago(HOUR), refreshAt: ahead(HOUR)});
  for (const name of ['basic', 'deluxe']) {
    await plan(name);
    const s = await state();
    assert.deepEqual([s.plan, s.swipeLimit, s.swipesLeft, s.refreshInMs], [name, null, null, null]);
    assert.equal((await answer(name === 'basic' ? 'p1' : 'p2')).status, 200);
  }
  await plan('deluxe', ago(1000));
  assert.equal((await state()).plan, 'free');
  assert.equal((await answer('p3')).status, 429);
});
test('Special Interest needs a plan: one a day in Basic, five in Deluxe', async () => {
  assert.equal((await answer('p0', 'specialInterest')).error.details.reason, 'premiumRequired');
  await plan('basic');
  assert.equal((await answer('p0', 'specialInterest')).status, 200);
  assert.equal((await answer('p1', 'specialInterest')).error.details.reason, 'specialLimit');
  await plan('deluxe');
  for (let i = 1; i < 5; i++) assert.equal((await answer(`p${i}`, 'specialInterest')).status, 200);
  assert.equal((await answer('p5', 'specialInterest')).error.details.reason, 'specialLimit');
  await db.doc('swipeQuotas/a').set({special: 5, specialSince: ago(25 * HOUR)});
  assert.equal((await state()).specialLeft, 5);
});
test('members cannot give themselves a plan or reset their allowance', async () => {
  for (const path of ['memberships/a', 'swipeQuotas/a', 'wallets/a', 'boosts/a', 'activity/a']) {
    const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${project}/databases/(default)/documents/${path}`;
    const headers = {Authorization: `Bearer ${token}`, 'Content-Type': 'application/json'};
    assert.equal((await fetch(url, {method: 'PATCH', headers, body: JSON.stringify({fields: {plan: {stringValue: 'deluxe'}}})})).status, 403);
    assert.equal((await fetch(url, {headers})).status, 403);
  }
  const mine = token; token = null;
  assert.equal((await call('getMembership')).status, 401);
  token = mine;
});
test('bought packs are used only after the allowance and run out', async () => {
  await db.doc('swipeQuotas/a').set({used: 20, since: ago(HOUR), refreshAt: ahead(HOUR)});
  await db.doc('wallets/a').set({swipes: 1, specials: 1});
  assert.equal((await answer('p1')).status, 200);
  assert.equal((await answer('p2')).status, 429);
  assert.equal((await answer('p3', 'specialInterest')).status, 200);
  assert.equal((await answer('p4', 'specialInterest')).error.details.reason, 'premiumRequired');
  await plan('basic');
  await db.doc('wallets/a').set({specials: 1});
  assert.equal((await answer('p4', 'specialInterest')).status, 200);
  assert.equal((await state()).extraSpecials, 1);
});
test('a boost costs one, lasts an hour and is not charged twice', async () => {
  assert.equal((await call('activateBoost')).error.details.reason, 'hidden');
  await db.doc('publicProfiles/a').set({uid: 'a', discoveryEnabled: true, age: 30});
  assert.equal((await call('activateBoost')).error.details.reason, 'noBoost');
  await db.doc('wallets/a').set({boosts: 2});
  const results = await Promise.all([call('activateBoost'), call('activateBoost')]);
  for (const r of results) assert.equal(r.status, 200);
  const s = await state();
  assert.equal(s.boosts, 1);
  assert.ok(s.boostInMs > .98 * HOUR && s.boostInMs <= HOUR);
  // Deluxe includes one a month, used before a bought one.
  await db.doc('boosts/a').delete(); await plan('deluxe');
  assert.equal((await state()).boosts, 2);
  assert.equal((await call('activateBoost')).result.boosts, 1);
  await db.doc('boosts/a').delete();
  assert.equal((await call('activateBoost')).result.boosts, 0);
});
