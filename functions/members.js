'use strict';
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {administrator} = require('./photo-review');
const {checkRef} = require('./photo-check');
const {currentAge} = require('./age');
const {FOREVER, memberCall, restricted, standingRef} = require('./standing');

// What an administrator can do with any member, reported or not. Everything
// that changes something is logged in `moderation`.
const DAY = 24 * 60 * 60 * 1000, FOUND = 20, DAYS = [30, 365];
const refuse = reason => { throw new HttpsError('failed-precondition', reason, {reason}); };
const invalid = () => { throw new HttpsError('invalid-argument', 'Invalid request'); };
const titled = text => text.toLocaleLowerCase('tr').replace(/(^|\s)\S/g, letter => letter.toLocaleUpperCase('tr'));

module.exports = ({options, uid, validUid, input, erase}) => {
  const db = getFirestore();
  async function reviewer(request, keys) {
    const user = uid(request);
    input(request.data, keys);
    await administrator(user);
    if (keys.includes('uid') && !validUid(request.data.uid)) invalid();
    return user;
  }
  const account = user => getAuth().getUser(user).catch(error => {
    if (error.code === 'auth/user-not-found') return null;
    throw error;
  });
  const entry = (user, action, by, more = {}) => ({uid: user, action, by, at: FieldValue.serverTimestamp(), ...more});
  const log = () => db.collection('moderation').doc();

  return {
    // By e-mail address, by id, or by the beginning of a name.
    findMembers: memberCall(options, async request => {
      await reviewer(request, ['query']);
      const query = typeof request.data.query === 'string' ? request.data.query.trim() : '';
      if (query.length < 2 || query.length > 128) invalid();
      let ids;
      if (query.includes('@')) {
        ids = await getAuth().getUserByEmail(query).then(user => [user.uid], error => {
          if (['auth/user-not-found', 'auth/invalid-email'].includes(error.code)) return [];
          throw error;
        });
      } else {
        const starts = [...new Set([query, titled(query)])].map(start => db.collection('profiles')
          .orderBy('displayName').startAt(start).endAt(`${start}\uf8ff`).limit(FOUND).get());
        const [own, ...pages] = await Promise.all([validUid(query) ? db.doc(`profiles/${query}`).get() : null, ...starts]);
        ids = [...new Set([...(own?.exists ? [query] : []), ...pages.flatMap(page => page.docs.map(doc => doc.id))])].slice(0, FOUND);
      }
      const docs = ids.length ? await db.getAll(...ids.flatMap(id => [db.doc(`profiles/${id}`), standingRef(id)])) : [];
      return {items: ids.map((id, i) => {
        const profile = docs[i * 2].data(), {displayName, city} = profile ?? {};
        return {uid: id, name: typeof displayName === 'string' ? displayName : null, age: currentAge(profile, null),
          city: typeof city === 'string' ? city : null, restricted: restricted(docs[i * 2 + 1])};
      })};
    }),

    // `sha` names the picture that was on the screen.
    removePhoto: memberCall(options, async request => {
      const by = await reviewer(request, ['uid', 'sha']), {uid: user, sha} = request.data;
      if (typeof sha !== 'string' || !/^[0-9a-f]{64}$/.test(sha)) invalid();
      await db.runTransaction(async tx => {
        const urls = (await tx.get(db.doc(`profiles/${user}`))).data()?.photoUrls;
        const refs = (Array.isArray(urls) ? urls : []).slice(0, 6).flatMap(url => { try { return [checkRef(url, user)]; } catch (_) { return []; } });
        const shown = (refs.length ? await tx.getAll(...refs) : []).filter(doc => doc.data()?.sha === sha && doc.data().status !== 'rejected');
        if (!shown.length) refuse('changed');
        for (const doc of shown) tx.update(doc.ref, {status: 'rejected', cleared: false, decidedAt: FieldValue.serverTimestamp(), decidedBy: by});
        tx.create(log(), entry(user, 'photo', by));
      });
      return {done: true};
    }),

    clearTexts: memberCall(options, async request => {
      const by = await reviewer(request, ['uid']), user = request.data.uid;
      await db.runTransaction(async tx => {
        const docs = await tx.getAll(db.doc(`profiles/${user}`), db.doc(`publicProfiles/${user}`));
        if (!docs[0].exists) refuse('changed');
        for (const doc of docs) if (doc.exists) tx.update(doc.ref, Object.fromEntries(
          ['bio', 'sentence', 'personalAnswer'].filter(key => doc.data()[key] !== undefined).map(key => [key, FieldValue.delete()]).concat([['updatedAt', FieldValue.serverTimestamp()]])));
        tx.create(log(), entry(user, 'texts', by));
      });
      return {done: true};
    }),

    // A plan (`days` null: without an end), or one-time extras on top of what is there.
    grantMember: memberCall(options, async request => {
      const by = await reviewer(request, ['uid', 'plan', 'days', 'swipes', 'specials', 'boosts']);
      const {uid: user, plan = null, days = null, ...rest} = request.data;
      const extras = Object.fromEntries(['swipes', 'specials', 'boosts'].map(key => [key, rest[key] ?? 0]).filter(([, n]) => n !== 0));
      if (!Object.values(extras).every(n => Number.isInteger(n) && n > 0 && n <= 1000) || (plan === null && !Object.keys(extras).length) ||
          (plan !== null && !['free', 'basic', 'deluxe'].includes(plan)) || (days !== null && (!DAYS.includes(days) || plan === null || plan === 'free'))) invalid();
      await db.runTransaction(async tx => {
        const [profile, wallet] = await tx.getAll(db.doc(`profiles/${user}`), db.doc(`wallets/${user}`));
        if (!profile.exists) refuse('changed');
        const ref = db.doc(`memberships/${user}`);
        if (plan === 'free') tx.delete(ref);
        else if (plan) tx.set(ref, {plan, expiresAt: days ? Timestamp.fromMillis(Date.now() + days * DAY) : FOREVER, source: 'administrator'});
        const have = key => Number.isInteger(wallet.data()?.[key]) && wallet.data()[key] > 0 ? wallet.data()[key] : 0;
        if (Object.keys(extras).length) tx.set(wallet.ref, Object.fromEntries(Object.entries(extras).map(([key, n]) => [key, have(key) + n])), {merge: true});
        tx.create(log(), entry(user, plan ? 'plan' : 'extras', by, {...(plan ? {plan} : {}), ...(days ? {days} : {}), ...extras}));
      });
      return {done: true};
    }),

    // For good. Whoever should not come back is closed first: the address
    // then stays barred. The reports about them are settled with it.
    eraseMember: memberCall({...options, timeoutSeconds: 300}, async request => {
      const by = await reviewer(request, ['uid']), user = request.data.uid;
      if (user === by || (await account(user))?.customClaims?.admin === true) refuse('administrator');
      await log().set(entry(user, 'erase', by));
      await erase(user);
      const open = await db.collection('reports').where('reportedUid', '==', user).where('status', '==', 'pending').limit(400).get();
      const batch = db.batch();
      for (const doc of open.docs) batch.update(doc.ref, {status: 'resolved', decision: 'erase', decidedBy: by, decidedAt: FieldValue.serverTimestamp()});
      await batch.commit();
      return {done: true};
    }),
  };
};
