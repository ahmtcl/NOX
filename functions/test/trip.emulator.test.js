'use strict';
const {test, before, beforeEach, after} = require('node:test');
const assert = require('node:assert/strict');
const wipe = require('./wipe');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {tripOf} = require('../trip');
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
  await db.doc(`profiles/${uid}`).set({uid, age, city, birthDate: Timestamp.fromDate(new Date(Date.UTC(new Date().getUTCFullYear() - age, 0, 1))), ...own});
}
before(async () => {
  try { await getAuth(admin).createUser({uid: 'a', email: 'a@test.invalid', password: 'EmulatorPass123!'}); }
  catch (e) { if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(e.code)) throw e; }
  token = (await (await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
    {method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({email: 'a@test.invalid', password: 'EmulatorPass123!', returnSecureToken: true})})).json()).idToken;
});
beforeEach(async () => {
  await wipe();
  await person('a', 30, 'Kadıköy / İSTANBUL');
  await person('ankara', 45, 'Ankara');
  await person('manisa', 24, 'manisa');
  await person('izmir', 31, 'İzmir');
  await person('nowhere', 33, 'Gizli');
});
after(() => deleteApp(admin));


const store = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${project}/databases/(default)/documents`;
async function set(data, as = token) {
  const r = await fetch(`http://127.0.0.1:5001/${project}/europe-west1/setTrip`, {method: 'POST',
    headers: {'Content-Type': 'application/json', ...(as ? {Authorization: `Bearer ${as}`} : {})}, body: JSON.stringify({data})});
  return {status: r.status, ...await r.json()};
}
const card = async uid => (await db.doc(`publicProfiles/${uid}`).get()).data();
const refused = (r, reason) => assert.equal(r.error?.details?.reason, reason, JSON.stringify(r));
const ok = r => assert.equal(r.status, 200, JSON.stringify(r));

test('with Deluxe discovery moves to the city for seven days', async () => {
  for (const name of [null, 'basic']) { if (name) await plan(name); refused(await set({city: 'izmir'}), 'premiumRequired'); }
  assert.equal((await card('a')).trip, undefined);
  await plan('deluxe'); ok(await set({city: 'izmir'}));
  const {city, until} = (await card('a')).trip;
  assert.equal(city, 'izmir'); assert.ok(Math.abs(until.toMillis() - Date.now() - 7 * DAY) < 60000);
  // Nearby people without asking; the member's own distance wins.
  assert.deepEqual(await names(), ['izmir', 'manisa']);
  assert.deepEqual(await names({distanceKm: 0}), ['izmir']);
  assert.deepEqual(await names({distanceKm: 1000}), ['ankara', 'izmir', 'manisa']);
  // The city filter would contradict it; the others still count.
  assert.deepEqual(await names({cities: ['ankara'], maxAge: 30}), ['manisa']);
  ok(await set({city: null})); assert.equal((await card('a')).trip, undefined);
  assert.equal((await names()).length, 4);
});
test('it ends by its time and with the plan', async () => {
  await plan('deluxe'); ok(await set({city: 'izmir'}));
  await plan('basic'); assert.equal((await names()).length, 4);
  ok(await set({city: null}));
  await plan('deluxe'); ok(await set({city: 'izmir'}));
  await db.doc('publicProfiles/a').update({'trip.until': at(-1000)});
  assert.equal((await names()).length, 4);
});
test('others see where someone is headed, not until when, and find them there', async () => {
  const seen = async (filter, extra) => (await list(filter, extra)).result.profiles.find(p => p.uid === 'ankara');
  await db.doc('publicProfiles/ankara').update({trip: {city: 'istanbul', until: at(DAY)}});
  const met = await seen({distanceKm: 0});
  assert.deepEqual([met.city, met.trip], ['Ankara', 'istanbul']);
  await plan('basic'); assert.ok(await seen({cities: ['istanbul']})); assert.ok(await seen({cities: ['ankara']}));
  assert.equal((await list(undefined, {uids: ['ankara'], limit: undefined})).result.profiles[0].trip, 'istanbul');
  await db.doc('publicProfiles/ankara').update({'trip.until': at(-1000)});
  assert.equal(await seen({distanceKm: 0}), undefined); assert.equal((await seen()).trip, undefined);
  for (const trip of [{city: 'constructor', until: at(DAY)}, {city: 'izmir'}, 'izmir', null]) assert.equal(tripOf({trip}), null);
});
test('only a province other than the own one, and never from the app itself', async () => {
  await plan('deluxe'); refused(await set({city: 'istanbul'}), 'sameCity');
  for (const data of [{}, {city: 'Berlin'}, {city: 7}, {city: 'constructor'}, {city: 'izmir', days: 90}]) assert.equal((await set(data)).status, 400);
  assert.equal((await set({city: 'izmir'}, null)).status, 401);
  const direct = fields => fetch(`${store}/publicProfiles/a?${Object.keys(fields).map(k => `updateMask.fieldPaths=${k}`).join('&')}`, {method: 'PATCH',
    headers: {'Content-Type': 'application/json', Authorization: `Bearer ${token}`}, body: JSON.stringify({fields})}).then(r => r.status);
  await db.doc('publicProfiles/a').update({discoveryEnabled: false});
  const value = {mapValue: {fields: {city: {stringValue: 'izmir'}}}};
  assert.equal(await direct({trip: value}), 403);
  ok(await set({city: 'izmir'}));
  assert.equal(await direct({city: {stringValue: 'Bursa'}}), 200);
  assert.equal(await direct({trip: value}), 403); assert.equal((await card('a')).trip.city, 'izmir');
  await db.doc('publicProfiles/a').delete(); refused(await set({city: 'van'}), 'incomplete'); ok(await set({city: null}));
});
