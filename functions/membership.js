'use strict';
const {getFirestore, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall: onCall} = require('./standing');

const HOUR = 60 * 60 * 1000;
// Free members get this many answers (pass or like). The pause starts with the
// last one; an unfinished allowance starts afresh after a day.
const FREE_SWIPES = 20, PAUSE = 12 * HOUR, DAY = 24 * HOUR;
const SPECIALS = {free: 0, basic: 1, deluxe: 5};
const BOOST = HOUR, FREE_BOOST_EVERY = 30 * DAY;

// The paid plan in effect, for functions that only need its name.
function planOf(membership, now = Date.now()) {
  const m = membership.data();
  return m && ['basic', 'deluxe'].includes(m.plan) && m.expiresAt?.toMillis?.() > now ? m.plan : 'free';
}

module.exports = ({options, uid, input}) => {
  const db = getFirestore();
  // Only the server writes these. A verified store purchase will write
  // `memberships` (a plan) or `wallets` (one-time packs: swipes, specials,
  // boosts); there is no client path to either.
  const refs = user => ['memberships', 'swipeQuotas', 'wallets'].map(name => db.doc(`${name}/${user}`));
  const count = value => Number.isInteger(value) && value > 0 ? value : 0;

  function read([membership, quota, wallet], now) {
    const q = quota.data() ?? {}, w = wallet.data() ?? {}, plan = planOf(membership, now);
    const freeBoost = plan === 'deluxe' && !(now - (w.freeBoostAt?.toMillis?.() ?? 0) < FREE_BOOST_EVERY);
    const refreshAt = q.refreshAt?.toMillis?.() ?? 0;
    const locked = refreshAt > now;
    const fresh = !locked && (refreshAt > 0 || !(now - (q.since?.toMillis?.() ?? 0) < DAY));
    const specialFresh = !(now - (q.specialSince?.toMillis?.() ?? 0) < DAY);
    return {plan, freeBoost, extraSwipes: count(w.swipes), extraSpecials: count(w.specials), boosts: count(w.boosts),
      refreshAt: locked ? refreshAt : null,
      used: fresh ? 0 : q.used ?? 0, since: fresh ? null : q.since,
      special: specialFresh ? 0 : q.special ?? 0, specialSince: specialFresh ? null : q.specialSince};
  }
  function view(s, now, boost) {
    const until = boost?.data()?.until?.toMillis?.() ?? 0;
    const free = s.plan === 'free';
    return {plan: s.plan, swipeLimit: free ? FREE_SWIPES : null,
      swipesLeft: free ? (s.refreshAt ? 0 : Math.max(0, FREE_SWIPES - s.used)) : null,
      // A duration, so a wrong clock on the phone cannot shift the countdown.
      refreshInMs: free && s.refreshAt ? s.refreshAt - now : null,
      specialLimit: SPECIALS[s.plan], specialLeft: Math.max(0, SPECIALS[s.plan] - s.special),
      extraSwipes: s.extraSwipes, extraSpecials: s.extraSpecials,
      boosts: s.boosts + (s.freeBoost ? 1 : 0), boostInMs: until > now ? until - now : null};
  }

  return {
    refs,
    // Checks the plan and returns the write for one new answer. The caller runs
    // it inside its own transaction, after all of its reads.
    spend(docs, type) {
      const [, quota, wallet] = docs, now = Date.now(), s = read(docs, now), at = Timestamp.fromMillis(now);
      if (type === 'specialInterest') {
        // The day's own allowance goes first, a bought pack after it.
        if (s.special >= SPECIALS[s.plan] && s.extraSpecials)
          return tx => tx.update(wallet.ref, {specials: FieldValue.increment(-1)});
        if (s.plan === 'free') throw new HttpsError('failed-precondition', 'premium-required', {reason: 'premiumRequired'});
        if (s.special >= SPECIALS[s.plan])
          throw new HttpsError('resource-exhausted', 'special-limit', {reason: 'specialLimit'});
        return tx => tx.set(quota.ref, {special: s.special + 1, specialSince: s.specialSince ?? at}, {merge: true});
      }
      if (s.plan !== 'free') return () => {};
      if (s.refreshAt || s.used >= FREE_SWIPES) {
        if (s.extraSwipes) return tx => tx.update(wallet.ref, {swipes: FieldValue.increment(-1)});
        throw new HttpsError('resource-exhausted', 'swipe-limit',
          {reason: 'swipeLimit', refreshInMs: s.refreshAt ? s.refreshAt - now : PAUSE});
      }
      const used = s.used + 1;
      return tx => tx.set(quota.ref, {used, since: s.since ?? at,
        refreshAt: used >= FREE_SWIPES ? Timestamp.fromMillis(now + PAUSE) : null}, {merge: true});
    },
    callables: {
      getMembership: onCall(options, async request => {
        const user = uid(request);
        input(request.data ?? {}, []);
        const [boost, ...docs] = await db.getAll(db.doc(`boosts/${user}`), ...refs(user));
        // Opening the app is what "active lately" means; no history is kept.
        await db.doc(`activity/${user}`).set({at: FieldValue.serverTimestamp()});
        const now = Date.now();
        return view(read(docs, now), now, boost);
      }),
      // Uses one boost: for an hour this member comes first in discovery.
      activateBoost: onCall(options, async request => {
        const user = uid(request);
        input(request.data ?? {}, []);
        await db.runTransaction(async tx => {
          const ref = db.doc(`boosts/${user}`), now = Date.now();
          const [boost, card, ...docs] = await tx.getAll(ref, db.doc(`publicProfiles/${user}`), ...refs(user));
          // A second tap must not cost a second boost.
          if (boost.data()?.until?.toMillis?.() > now) return;
          // Asked late: visibility.js needs planOf from here.
          if (card.data()?.discoveryEnabled !== true || require('./visibility').modeOf(card.data()) !== 'open')
            throw new HttpsError('failed-precondition', 'hidden', {reason: 'hidden'});
          const s = read(docs, now), wallet = docs[2].ref;
          if (!s.freeBoost && !s.boosts) throw new HttpsError('failed-precondition', 'no-boost', {reason: 'noBoost'});
          tx.set(wallet, s.freeBoost ? {freeBoostAt: Timestamp.fromMillis(now)} : {boosts: s.boosts - 1}, {merge: true});
          tx.set(ref, {until: Timestamp.fromMillis(now + BOOST)});
        });
        const [boost, ...docs] = await db.getAll(db.doc(`boosts/${user}`), ...refs(user));
        const now = Date.now();
        return view(read(docs, now), now, boost);
      }),
    },
  };
};
module.exports.planOf = planOf;
