'use strict';
const {getFirestore, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall} = require('./standing');
const {planOf} = require('./membership');

// How a member can be found, kept as `visibility` on their public profile:
//   nothing              everyone they suit meets them
//   {mode: 'away', until}  on a break; `until` null until they come back
//                          (`back: 'incognito'` when that is what it returns to)
//   {mode: 'incognito'}    only the people they showed interest in meet them
// A break ends by its own time, so nothing has to run for it. Incognito
// belongs to Deluxe: when the plan ends the member is hidden from everyone,
// and sees nobody, until they choose again. Never opened without asking.
const DAY = 24 * 60 * 60 * 1000, DAYS = [1, 7];

function modeOf(card, now = Date.now()) {
  // A card switched off by an older app counts as a break without an end.
  if (card?.discoveryEnabled === false) return 'away';
  const {mode, until, back} = card?.visibility ?? {};
  if (mode === 'incognito') return 'incognito';
  if (mode !== 'away') return 'open';
  if (!(until?.toMillis?.() <= now)) return 'away';
  return back === 'incognito' ? 'incognito' : 'open';
}

/** Which of these people the viewer may come across. `read` is getAll. */
async function findable(read, viewer, cards) {
  const db = getFirestore(), found = new Set(), hidden = [];
  for (const doc of cards) {
    if (doc.data()?.discoveryEnabled !== true) continue;
    const mode = modeOf(doc.data());
    if (mode === 'open') found.add(doc.id);
    if (mode === 'incognito') hidden.push(doc.id);
  }
  const rows = hidden.length ? await read(...hidden.flatMap(id => [db.doc(`interactions/${id}_${viewer}`), db.doc(`memberships/${id}`)])) : [];
  hidden.forEach((id, i) => {
    const [interest, membership] = rows.slice(i * 2, i * 2 + 2);
    if (['like', 'specialInterest'].includes(interest.data()?.type) && planOf(membership) === 'deluxe') found.add(id);
  });
  return found;
}

/** Looking around goes with being found, except for a paid incognito. */
const mayLook = (card, membership) => {
  const mode = modeOf(card);
  return mode === 'open' || (mode === 'incognito' && planOf(membership) === 'deluxe');
};

module.exports = {
  modeOf, findable, mayLook,
  callables: ({options, uid, input}) => ({
    setVisibility: memberCall(options, async request => {
      const user = uid(request);
      input(request.data, ['mode', 'days']);
      const {mode, days = null} = request.data;
      if (!['open', 'away', 'incognito', 'back'].includes(mode) || (days !== null && (mode !== 'away' || !DAYS.includes(days))))
        throw new HttpsError('invalid-argument', 'Invalid visibility');
      const db = getFirestore();
      await db.runTransaction(async tx => {
        const [card, profile, preferences, membership] = await tx.getAll(...['publicProfiles', 'profiles', 'preferences', 'memberships'].map(name => db.doc(`${name}/${user}`)));
        if (mode === 'incognito' && planOf(membership) !== 'deluxe')
          throw new HttpsError('failed-precondition', 'premium-required', {reason: 'premiumRequired'});
        // Without a birth date nobody was ever in discovery.
        if (!card.exists || !profile.data()?.birthDate) throw new HttpsError('failed-precondition', 'incomplete', {reason: 'incomplete'});
        const until = days ? Timestamp.fromMillis(Date.now() + days * DAY) : null;
        // `back` ends a break; whoever was incognito before it stays incognito.
        const before = card.data().visibility, hidden = before?.mode === 'incognito' || before?.back === 'incognito';
        const next = mode === 'back' ? (hidden ? 'incognito' : 'open') : mode;
        tx.update(card.ref, {discoveryEnabled: true, updatedAt: FieldValue.serverTimestamp(),
          visibility: next === 'open' ? FieldValue.delete() : next === 'away' ? {mode: next, until, ...(hidden ? {back: 'incognito'} : {})} : {mode: next}});
        if (preferences.data()?.discoveryEnabled === false) tx.update(preferences.ref, {discoveryEnabled: true});
      });
      return {done: true};
    }),
  }),
};
