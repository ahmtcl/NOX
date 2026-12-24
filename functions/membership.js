'use strict';
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const {onCall, HttpsError} = require('firebase-functions/v2/https');

const HOUR = 60 * 60 * 1000;
// Free members get this many answers (pass or like). The pause starts with the
// last one; an unfinished allowance starts afresh after a day.
const FREE_SWIPES = 20, PAUSE = 12 * HOUR, DAY = 24 * HOUR;
const SPECIALS = {free: 0, basic: 1, deluxe: 5};

module.exports = ({options, uid, input}) => {
  const db = getFirestore();
  // Only the server writes either document. A verified store purchase will
  // write `memberships`; there is no client path to a paid plan.
  const refs = user => [db.doc(`memberships/${user}`), db.doc(`swipeQuotas/${user}`)];

  function read(membership, quota, now) {
    const m = membership.data(), q = quota.data() ?? {};
    const paid = m && ['basic', 'deluxe'].includes(m.plan) && m.expiresAt?.toMillis?.() > now;
    const plan = paid ? m.plan : 'free';
    const refreshAt = q.refreshAt?.toMillis?.() ?? 0;
    const locked = refreshAt > now;
    const fresh = !locked && (refreshAt > 0 || !(now - (q.since?.toMillis?.() ?? 0) < DAY));
    const specialFresh = !(now - (q.specialSince?.toMillis?.() ?? 0) < DAY);
    return {plan, refreshAt: locked ? refreshAt : null,
      used: fresh ? 0 : q.used ?? 0, since: fresh ? null : q.since,
      special: specialFresh ? 0 : q.special ?? 0, specialSince: specialFresh ? null : q.specialSince};
  }
  function view(s, now) {
    const free = s.plan === 'free';
    return {plan: s.plan, swipeLimit: free ? FREE_SWIPES : null,
      swipesLeft: free ? (s.refreshAt ? 0 : Math.max(0, FREE_SWIPES - s.used)) : null,
      // A duration, so a wrong clock on the phone cannot shift the countdown.
      refreshInMs: free && s.refreshAt ? s.refreshAt - now : null,
      specialLimit: SPECIALS[s.plan], specialLeft: Math.max(0, SPECIALS[s.plan] - s.special)};
  }

  return {
    refs,
    // Checks the plan and returns the write for one new answer. The caller runs
    // it inside its own transaction, after all of its reads.
    spend(membership, quota, type) {
      const now = Date.now(), s = read(membership, quota, now), at = Timestamp.fromMillis(now);
      if (type === 'specialInterest') {
        if (s.plan === 'free') throw new HttpsError('failed-precondition', 'premium-required', {reason: 'premiumRequired'});
        if (s.special >= SPECIALS[s.plan])
          throw new HttpsError('resource-exhausted', 'special-limit', {reason: 'specialLimit'});
        return tx => tx.set(quota.ref, {special: s.special + 1, specialSince: s.specialSince ?? at}, {merge: true});
      }
      if (s.plan !== 'free') return () => {};
      if (s.refreshAt || s.used >= FREE_SWIPES)
        throw new HttpsError('resource-exhausted', 'swipe-limit',
          {reason: 'swipeLimit', refreshInMs: s.refreshAt ? s.refreshAt - now : PAUSE});
      const used = s.used + 1;
      return tx => tx.set(quota.ref, {used, since: s.since ?? at,
        refreshAt: used >= FREE_SWIPES ? Timestamp.fromMillis(now + PAUSE) : null}, {merge: true});
    },
    callables: {
      getMembership: onCall(options, async request => {
        const user = uid(request);
        input(request.data ?? {}, []);
        const [membership, quota] = await db.getAll(...refs(user));
        const now = Date.now();
        return view(read(membership, quota, now), now);
      }),
    },
  };
};
