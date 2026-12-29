'use strict';
const {createHash} = require('node:crypto');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall: onCall} = require('./standing');
const {currentAge} = require('./age');
const {checkPhoto} = require('./photo-check');

// Photos waiting for a person, shown in the app to administrators only
// (scripts/set-admin.js). The account is read on every call, so taking the
// right away works at once and not when a token runs out.
const PAGE = 30;
async function administrator(user) {
  const account = await getAuth().getUser(user).catch(() => null);
  if (!account || account.disabled || account.customClaims?.admin !== true) throw new HttpsError('permission-denied', 'Access denied');
}

// Reports first: someone has already complained. Then the longest waiting.
async function waiting(db) {
  const time = item => item.checkedAt?.toMillis?.() ?? 0;
  return (await db.collection('photoChecks').where('status', '==', 'review').limit(200).get())
    .docs.map(doc => ({id: doc.id, ...doc.data()}))
    .sort((a, b) => (b.reason === 'reported') - (a.reason === 'reported') || time(a) - time(b));
}

// `sha` ties a decision to the picture that was looked at: a file replaced in
// the meantime is judged on its own.
async function decide(db, id, decision, {sha, by} = {}) {
  const ref = db.doc(`photoChecks/${id}`);
  await db.runTransaction(async tx => {
    const check = (await tx.get(ref)).data();
    if (!check) throw new HttpsError('not-found', 'No such photo');
    if (sha !== undefined && check.sha !== sha) throw new HttpsError('failed-precondition', 'Photo changed');
    if (decision === 'undo') {
      // Only a person's decision can be taken back, never an automatic one.
      if (!check.decidedAt) throw new HttpsError('failed-precondition', 'Nothing to undo');
      tx.update(ref, {status: 'review', cleared: false, decidedAt: FieldValue.delete(), decidedBy: FieldValue.delete()});
      return;
    }
    if (check.status !== 'review') throw new HttpsError('failed-precondition', 'Already decided');
    const approve = decision === 'approve';
    tx.update(ref, {status: !approve ? 'rejected' : check.faces ? 'ok' : 'noFace', cleared: approve,
      decidedAt: FieldValue.serverTimestamp(), decidedBy: by ?? 'script'});
  });
}

module.exports = {
  administrator, waiting, decide,
  callables: ({options, uid, input}) => {
    const validId = id => { if (typeof id !== 'string' || !/^[0-9a-f]{64}$/.test(id)) throw new HttpsError('invalid-argument', 'Invalid photo'); };
    return {
      getPhotoReviews: onCall(options, async request => {
        const user = uid(request);
        input(request.data, []);
        await administrator(user);
        const db = getFirestore(), all = await waiting(db), page = all.slice(0, PAGE);
        const profiles = page.length ? await db.getAll(...page.map(item => db.doc(`profiles/${item.uid}`))) : [];
        return {total: all.length, items: page.map((item, i) => {
          const profile = profiles[i].data(), {displayName} = profile ?? {};
          return {id: item.id, reason: item.reason, name: typeof displayName === 'string' ? displayName : null, age: currentAge(profile, null)};
        })};
      }),
      // Null when the photo no longer waits: deleted, replaced or decided.
      getReviewPhoto: onCall({...options, memory: '512MiB', timeoutSeconds: 60}, async request => {
        const user = uid(request);
        input(request.data, ['id']); validId(request.data.id);
        await administrator(user);
        const ref = getFirestore().doc(`photoChecks/${request.data.id}`), before = (await ref.get()).data();
        if (before?.status !== 'review') return {bytes: null, sha: null};
        let check;
        try { check = await checkPhoto(before.url, before.uid); }
        catch (error) {
          if (error.code !== 404) throw new HttpsError('unavailable', 'Photo unavailable');
          // The file is gone, but its likeness stays known, so uploading it
          // again does not get around the review.
          await getFirestore().runTransaction(async tx => {
            const now = (await tx.get(ref)).data();
            if (now?.sha === before.sha && now.status === 'review') tx.update(ref, {status: 'rejected', reason: 'removed'});
          });
          return {bytes: null, sha: null};
        }
        if (check.status === 'pending') throw new HttpsError('unavailable', 'Photo unavailable');
        return check.status === 'review'
          ? {bytes: check.bytes.toString('base64'), sha: createHash('sha256').update(check.bytes).digest('hex')} : {bytes: null, sha: null};
      }),
      decidePhoto: onCall(options, async request => {
        const user = uid(request), {data} = request;
        input(data, ['id', 'sha', 'decision']); validId(data.id); validId(data.sha);
        if (!['approve', 'reject', 'undo'].includes(data.decision)) throw new HttpsError('invalid-argument', 'Invalid decision');
        await administrator(user);
        await decide(getFirestore(), data.id, data.decision, {sha: data.sha, by: user});
        return {done: true};
      }),
    };
  },
};
