'use strict';
const {getFirestore, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall, restricted, standingRef} = require('./standing');

// NOX is for adults. Rules accept only an adult birth date, once; the age
// itself is a number the phone sends along, so nothing here relies on it.
const ADULT = 18;

/** Full years on UTC dates; `fallback` when no birth date is recorded. */
function currentAge(profile, fallback, now = new Date()) {
  const born = profile?.birthDate?.toDate?.();
  if (!born) return fallback;
  const before = now.getUTCMonth() < born.getUTCMonth() || (now.getUTCMonth() === born.getUTCMonth() && now.getUTCDate() < born.getUTCDate());
  return now.getUTCFullYear() - born.getUTCFullYear() - (before ? 1 : 0);
}
const isAdult = profile => currentAge(profile, 0) >= ADULT;
const profileRef = user => getFirestore().doc(`profiles/${user}`);

// The ways to meet people. An account that never gave its birth date cannot
// use them; without them there is no match, and without a match no chat.
const adultCall = (options, handler) => memberCall(options, async request => {
  if (request.auth?.uid && !isAdult((await profileRef(request.auth.uid).get()).data()))
    throw new HttpsError('failed-precondition', 'Birth date missing', {reason: 'incomplete'});
  return handler(request);
});

module.exports = {
  adultCall, currentAge, isAdult,
  callables: ({options, uid, input}) => ({
    // Asked before a birth date is accepted in the app. Someone under 18 stays
    // out until that birthday, so another date cannot simply be tried. The
    // birth date is not stored, only the day the account opens.
    declareBirthDate: memberCall(options, async request => {
      const user = uid(request);
      input(request.data, ['birthDate']);
      const [, y, m, d] = (/^(\d{4})-(\d{2})-(\d{2})$/.exec(request.data.birthDate) ?? []).map(Number);
      const born = new Date(Date.UTC(y, m - 1, d));
      if (!y || born.getUTCMonth() !== m - 1 || born.getUTCDate() !== d || born > new Date() || y < 1900)
        throw new HttpsError('invalid-argument', 'Invalid birth date');
      const birthday = Timestamp.fromMillis(Date.UTC(y + ADULT, m - 1, d));
      if (birthday.toMillis() <= Date.now()) return {adult: true};
      await getFirestore().runTransaction(async tx => {
        const [profile, standing] = await tx.getAll(profileRef(user), standingRef(user));
        // A member already gave a birth date, and that one is final.
        if (isAdult(profile.data()) || restricted(standing)) throw new HttpsError('failed-precondition', 'Already recorded', {reason: 'changed'});
        tx.set(standingRef(user), {status: 'suspended', reason: 'underage', until: birthday, seen: false, declared: true, at: FieldValue.serverTimestamp()});
      });
      return {adult: false};
    }),
  }),
};
