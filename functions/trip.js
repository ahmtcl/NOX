'use strict';
const {getFirestore, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall} = require('./standing');
const {planOf} = require('./membership');
const {cities, cityId} = require('./cities');

// Discovery in another city, kept as `trip: {city, until}` on the public
// profile. It ends by its own time, so nothing has to run for it.
const DAYS = 7, DAY = 24 * 60 * 60 * 1000;
// How far around that city people are looked for unless the member says so.
const AROUND = 100;

/** The city id a member is discovering, or null. */
function tripOf(card, now = Date.now()) {
  const {city, until} = card?.trip ?? {};
  return typeof city === 'string' && Object.hasOwn(cities, city) && until?.toMillis?.() > now ? city : null;
}
/** What the viewer searches with: from there, and by distance alone. */
const elsewhere = (trip, mine, filter) => trip
  ? {mine: {...mine, city: trip}, filter: {...filter, distanceKm: filter.distanceKm ?? AROUND, cities: undefined}}
  : {mine, filter};

module.exports = {
  tripOf, elsewhere,
  callables: ({options, uid, input}) => ({
    // `city: null` goes back home, with or without the plan.
    setTrip: memberCall(options, async request => {
      const user = uid(request);
      input(request.data, ['city']);
      const {city} = request.data;
      if (city !== null && !(typeof city === 'string' && Object.hasOwn(cities, city))) throw new HttpsError('invalid-argument', 'Invalid city');
      const db = getFirestore();
      await db.runTransaction(async tx => {
        const [card, profile, membership] = await tx.getAll(...['publicProfiles', 'profiles', 'memberships'].map(name => db.doc(`${name}/${user}`)));
        if (!card.exists) {
          if (city === null) return;
          throw new HttpsError('failed-precondition', 'incomplete', {reason: 'incomplete'});
        }
        if (city !== null) {
          if (planOf(membership) !== 'deluxe') throw new HttpsError('failed-precondition', 'premium-required', {reason: 'premiumRequired'});
          if (cityId(profile.data()?.city) === city) throw new HttpsError('failed-precondition', 'same-city', {reason: 'sameCity'});
        }
        tx.update(card.ref, {updatedAt: FieldValue.serverTimestamp(),
          trip: city === null ? FieldValue.delete() : {city, until: Timestamp.fromMillis(Date.now() + DAYS * DAY)}});
      });
      return {done: true};
    }),
  }),
};
