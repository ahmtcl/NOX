'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {cityId, distanceKm, cities} = require('../cities');
const project = 'demo-nox';
if (process.env.GCLOUD_PROJECT !== project || !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST) throw Error('Demo Auth/Functions/Firestore emulators required');
const admin = initializeApp({projectId: project}), db = getFirestore(admin);
const at = ms => Timestamp.fromMillis(Date.now() + ms), DAY = 864e5;
let token;
async function list(filter, extra = {}) {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/getAnonymousProfiles`, {method: 'POST',
    headers: {'Content-Type': 'application/json', Authorization: `Bearer ${token}`},
    body: JSON.stringify({data: {limit: 30, ...(filter ? {filter} : {}), ...extra}})});
  return {status: r.status, ...await r.json()};
}
const names = async (filter, extra) => (await list(filter, extra)).result.profiles.map(p => p.uid);
const plan = name => db.doc('memberships/a').set({plan: name, expiresAt: at(DAY)});
async function person(uid, age, city, open = {}, own = {}) {
  await db.doc(`publicProfiles/${uid}`).set({uid, discoveryEnabled: true, age, city, ...open});
  await db.doc(`profiles/${uid}`).set({uid, age, city, ...own});
}
before(async () => {
  try { await getAuth(admin).createUser({uid: 'a', email: 'a@test.invalid', password: 'EmulatorPass123!'}); }
  catch (e) { if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(e.code)) throw e; }
  token = (await (await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
    {method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({email: 'a@test.invalid', password: 'EmulatorPass123!', returnSecureToken: true})})).json()).idToken;
});
beforeEach(async () => {
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`, {method: 'DELETE'});
  await person('a', 30, 'Kadıköy / İSTANBUL', {}, {lifeGoals: ['growth', 'love'], musicPreferences: ['jazz']});
  await person('ankara', 45, 'Ankara', {lifeGoals: ['growth', 'love'], musicPreferences: ['jazz']});
  await person('bursa', 24, 'bursa', {freeTimePreferences: ['book']}, {photoUrls: ['x']});
  await person('istanbul', 31, 'istanbul', {conversationStyles: ['deepTalk']});
  await person('nowhere', 33, 'Gizli');
  await db.doc('activity/istanbul').set({at: at(-DAY)});
  await db.doc('activity/ankara').set({at: at(-4 * DAY)});
});
after(() => deleteApp(admin));

test('typed cities are recognised and measured', () => {
  for (const [typed, id] of [['İSTANBUL', 'istanbul'], ['ISPARTA', 'isparta'], ['Kadıköy, İstanbul', 'istanbul'],
    ['şanlıurfa', 'sanliurfa'], ['Urfa', 'sanliurfa'], ['Hakkâri', 'hakkari'], ['Berlin', null], ['constructor', null], [7, null]])
    assert.equal(cityId(typed), id, String(typed));
  assert.equal(Object.keys(cities).length, 81);
  const near = (a, b, km) => assert.ok(Math.abs(distanceKm(a, b) - km) < 20, `${a}-${b} ${distanceKm(a, b)}`);
  near('istanbul', 'ankara', 350); near('istanbul', 'bursa', 91); near('izmir', 'van', 1407);
});
test('everyone may filter by distance; the rest is ignored without a plan', async () => {
  assert.deepEqual(await names(), ['ankara', 'bursa', 'istanbul', 'nowhere']);
  assert.deepEqual(await names({distanceKm: 0}), ['istanbul']);
  assert.deepEqual(await names({distanceKm: 100}), ['bursa', 'istanbul']);
  assert.deepEqual(await names({distanceKm: 500, minAge: 40, cities: ['ankara'], withPhoto: true}), ['ankara', 'bursa', 'istanbul']);
  await db.doc('profiles/a').update({city: 'Berlin'});
  assert.equal((await names({distanceKm: 0})).length, 4);
});
test('Basic adds age, cities and interests; Deluxe filters stay ignored', async () => {
  await plan('basic');
  assert.deepEqual(await names({minAge: 25, maxAge: 40}), ['istanbul', 'nowhere']);
  assert.deepEqual(await names({minAge: 33, maxAge: 80}), ['ankara', 'nowhere']);
  assert.deepEqual(await names({cities: ['ankara', 'bursa']}), ['ankara', 'bursa']);
  assert.deepEqual(await names({interests: ['book', 'jazz']}), ['ankara', 'bursa']);
  assert.equal((await names({withPhoto: true, activeRecently: true, minCommon: 3})).length, 4);
});
test('Deluxe filters each narrow the list and combine', async () => {
  await plan('deluxe');
  assert.deepEqual(await names({withPhoto: true}), ['bursa']);
  assert.deepEqual(await names({activeRecently: true}), ['istanbul']);
  assert.deepEqual(await names({minCommon: 3}), ['ankara']);
  assert.deepEqual(await names({conversationStyles: ['deepTalk']}), ['istanbul']);
  assert.deepEqual(await names({lifeGoals: ['love']}), ['ankara']);
  assert.deepEqual(await names({lifeGoals: ['love'], maxAge: 40}), []);
  // Whoever is active is never part of the answer.
  assert.ok((await list()).result.profiles.every(p => !('activeAt' in p) && !('photoUrls' in p)));
});
test('malformed filters are refused', async () => {
  for (const bad of [[], 'x', {x: 1}, {distanceKm: -1}, {minAge: 17}, {minAge: 40, maxAge: 30}, {cities: ['berlin']},
    {interests: ['a b']}, {withPhoto: 1}, {minCommon: 0}]) assert.equal((await list(bad)).status, 400, JSON.stringify(bad));
});
test('boosted people come first once, but only where they suit', async () => {
  await db.doc('boosts/istanbul').set({until: at(60000)});
  await db.doc('boosts/bursa').set({until: at(-1000)});
  const found = (await list()).result.profiles;
  assert.deepEqual(found.map(p => p.uid), ['istanbul', 'ankara', 'bursa', 'nowhere']);
  assert.deepEqual(found.map(p => p.boosted ?? false), [true, false, false, false]);
  assert.ok(!(await names(null, {limit: 1, cursor: 'ankara'})).includes('istanbul'));
  await db.doc('interactions/a_istanbul').set({fromUid: 'a', toUid: 'istanbul', type: 'pass'});
  assert.ok(!(await names()).includes('istanbul'));
  await db.doc('interactions/a_istanbul').delete();
  await db.doc('blocks/istanbul_a').set({blockerUid: 'istanbul', blockedUid: 'a'});
  assert.ok(!(await names()).includes('istanbul'));
});
