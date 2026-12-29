'use strict';
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {getStorage} = require('firebase-admin/storage');
const {onCall: openCall, HttpsError} = require('firebase-functions/v2/https');
const {keepOut, memberCall: onCall} = require('./standing');
const {eraseVoices} = require('./voice');

// A stolen or forgotten session must not be able to erase an account.
const RECENT_LOGIN_SECONDS = 10 * 60;

module.exports = ({options, uid, validUid, input}) => {
  const db = getFirestore();

  async function deleteEach(query, first = () => {}) {
    for (;;) {
      const page = await query.limit(100).get();
      if (page.empty) return;
      for (const doc of page.docs) {
        await first(doc);
        await db.recursiveDelete(doc.ref);
      }
    }
  }

  // Idempotent: a retry after a partial failure continues where it stopped.
  // The Auth user goes last so the caller can still authenticate a retry.
  async function erase(user) {
    // Runs first: it needs the address the account still has.
    const barred = await keepOut(user);
    // Leave discovery first, so nobody can reach a half-deleted account.
    await db.doc(`publicProfiles/${user}`).delete();
    for (const field of ['userAUid', 'userBUid']) {
      for (const name of ['matches', 'conversations', 'discoveryConversations', 'discoverySessions'])
        await deleteEach(db.collection(name).where(field, '==', user),
          // Recordings go first: afterwards nobody would know of them.
          name === 'discoveryConversations' ? doc => eraseVoices(doc.id.replace(/^discovery_/, '')) : undefined);
    }
    await deleteEach(db.collection('interactions').where('fromUid', '==', user));
    await deleteEach(db.collection('interactions').where('toUid', '==', user));
    await deleteEach(db.collection('photoGuesses').where('viewerUid', '==', user));
    await deleteEach(db.collection('photoGuesses').where('targetUid', '==', user));
    await deleteEach(db.collection('photoChecks').where('uid', '==', user));
    await deleteEach(db.collection('devices').where('uid', '==', user));
    await deleteEach(db.collection('blocks').where('blockerUid', '==', user));
    await deleteEach(db.collection('blocks').where('blockedUid', '==', user));
    await getStorage().bucket().deleteFiles({prefix: `users/${user}/`});
    await getStorage().bucket().file(`verifications/${user}.jpg`).delete({ignoreNotFound: true});
    for (const name of ['preferences', 'private_profiles', 'profiles', 'swipeQuotas', 'memberships', 'wallets', 'boosts', 'activity', 'photoLimits', 'verifications', 'inbox', 'notificationSettings', 'messageRates', 'users'])
      await db.recursiveDelete(db.doc(`${name}/${user}`));
    // A restriction outlives the account; a warning does not.
    if (!barred) await db.doc(`standing/${user}`).delete();
    // Reports stay: they protect other members and hold no profile data.
    try {
      await getAuth().deleteUser(user);
    } catch (error) {
      if (error.code !== 'auth/user-not-found') throw error;
    }
  }

  return {erase, callables: {
    // Also called from the web page (site/hesap-sil), which has no App Check.
    // The fresh sign-in below is what protects it.
    deleteAccount: openCall({...options, enforceAppCheck: false, timeoutSeconds: 300}, async request => {
      const user = uid(request);
      input(request.data, []);
      const signedInAt = request.auth.token.auth_time;
      if (!Number.isInteger(signedInAt) || Date.now() / 1000 - signedInAt > RECENT_LOGIN_SECONDS)
        throw new HttpsError('failed-precondition', 'recent-login-required');
      await erase(user);
      return {deleted: true};
    }),

    // Ends a match for both people. Neither is told who ended it.
    endMatch: onCall(options, async request => {
      const caller = uid(request), data = request.data;
      input(data, ['otherUid']);
      if (!validUid(data.otherUid) || data.otherUid === caller)
        throw new HttpsError('invalid-argument', 'Invalid pair');
      const id = [caller, data.otherUid].sort().join('_');
      await db.runTransaction(async tx => {
        const matchRef = db.doc(`matches/${id}`), sessionRef = db.doc(`discoverySessions/${id}`);
        const own = db.doc(`interactions/${caller}_${data.otherUid}`);
        const [match, session, interest] = await tx.getAll(matchRef, sessionRef, own);
        if (!match.exists || ![match.data().userAUid, match.data().userBUid].includes(caller))
          throw new HttpsError('permission-denied', 'Operation not permitted');
        const updatedAt = FieldValue.serverTimestamp();
        if (match.data().status === 'active') tx.update(matchRef, {status: 'ended', updatedAt});
        if (session.exists && session.data().status !== 'closed') tx.update(sessionRef, {status: 'closed', updatedAt});
        if (interest.exists && interest.data().type !== 'pass')
          tx.update(own, {type: 'pass', specialInterestReason: FieldValue.delete(), updatedAt});
      });
      return {ended: true};
    }),
  }};
};
