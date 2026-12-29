'use strict';
const {createHash} = require('node:crypto');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, Timestamp, FieldValue} = require('firebase-admin/firestore');
const {onDocumentCreated} = require('firebase-functions/v2/firestore');
const {onCall, HttpsError} = require('firebase-functions/v2/https');

// `standing/{uid}` is what an administrator decided about an account:
//   until   closed to the member before this time; the epoch for a warning
//   status  warned | suspended | closed
//   reason  one of the report reasons, shown to the member
//   seen    whether the member has read the warning
//   declared  true when the member said to be under 18; see age.js
// The member may read it, so it names nobody. Rules check the same `until`.
const FOREVER = Timestamp.fromDate(new Date('9999-01-01T00:00:00Z'));
const NEVER = Timestamp.fromMillis(0);
const standingRef = user => getFirestore().doc(`standing/${user}`);
const restricted = doc => (doc.data()?.until?.toMillis?.() ?? 0) > Date.now();

// Every callable goes through here, so a restricted account cannot get around
// the app. Deleting one's own account is the only exception.
const memberCall = (options, handler) => onCall(options, async request => {
  if (request.auth?.uid && restricted(await standingRef(request.auth.uid).get()))
    throw new HttpsError('permission-denied', 'Account restricted', {reason: 'restricted'});
  return handler(request);
});

// A restricted member who erases the account must not walk back in with the
// same address. Only a hash of it is kept, and only while it matters.
const barredRef = email => getFirestore().doc(`barred/${createHash('sha256').update(email.trim().toLowerCase()).digest('hex')}`);
const emailOf = user => getAuth().getUser(user).then(account => account.email ?? null, error => {
  if (error.code === 'auth/user-not-found') return null;
  throw error;
});
async function keepOut(user) {
  const standing = await standingRef(user).get();
  if (!restricted(standing)) return false;
  const email = await emailOf(user), {status, reason, until} = standing.data();
  if (email) await barredRef(email).set({status, reason, until});
  return true;
}
async function letIn(user) {
  const email = await emailOf(user);
  if (email) await barredRef(email).delete();
}

module.exports = {
  FOREVER, NEVER, letIn, keepOut, memberCall, restricted, standingRef,
  callables: ({options, uid, input}) => ({
    acknowledgeWarning: memberCall(options, async request => {
      const user = uid(request);
      input(request.data, []);
      await getFirestore().runTransaction(async tx => {
        if ((await tx.get(standingRef(user))).data()?.status === 'warned') tx.update(standingRef(user), {seen: true});
      });
      return {done: true};
    }),
    keepBarredOut: onDocumentCreated({document: 'profiles/{uid}', region: options.region, maxInstances: options.maxInstances, retry: true}, async event => {
      const user = event.params.uid, email = await emailOf(user);
      if (!email) return;
      const barred = await barredRef(email).get();
      if (!restricted(barred)) return;
      const {status, reason, until} = barred.data();
      await standingRef(user).set({status, reason, until, seen: false, at: FieldValue.serverTimestamp()});
    }),
  }),
};
