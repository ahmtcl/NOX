'use strict';
const {createHash, randomInt} = require('node:crypto');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {getStorage} = require('firebase-admin/storage');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall: onCall} = require('./standing');
const {currentAge} = require('./age');
const {logger} = require('firebase-functions/v2');
const sharp = require('sharp');
const {annotate, checkPhoto, checkRef, judge, withinDay} = require('./photo-check');
const {administrator} = require('./photo-review');

// A member copies a pose picked here, and an administrator compares that
// selfie with the profile photos. `verifications/{uid}` holds
//   started   a pose was given, no selfie yet
//   waiting   a selfie waits for a person
//   verified  with `photos`, the exact pictures it was compared with
//   rejected  with the reason
// The selfie is deleted with the decision.
const PLACES = ['cheek', 'chin', 'head'], MINUTES = 15, PAGE = 30;
const REASONS = ['different', 'pose', 'unclear'];
const refuse = reason => { throw new HttpsError('failed-precondition', reason, {reason}); };
const sha = value => createHash('sha256').update(value).digest('hex');
const isSha = value => typeof value === 'string' && /^[0-9a-f]{64}$/.test(value);
const selfieFile = user => getStorage().bucket().file(`verifications/${user}.jpg`);
const firstPhoto = profile => Array.isArray(profile?.photoUrls) && typeof profile.photoUrls[0] === 'string' ? profile.photoUrls[0] : null;

// The mark says one thing: the first photo is of the person who took the
// selfie. Another first photo, or one that is held, has no mark.
const holds = (verification, check) => verification?.status === 'verified' && check?.status === 'ok' &&
  Array.isArray(verification.photos) && verification.photos.includes(check.sha);

// Which of these [uid, profile] pairs carry the mark. `read` is getAll of a
// transaction or of the database.
async function verifiedAmong(read, people) {
  const db = getFirestore();
  const rows = people.flatMap(([user, profile]) => {
    try { const url = firstPhoto(profile); return url ? [[user, checkRef(url, user)]] : []; } catch (_) { return []; }
  });
  if (!rows.length) return new Set();
  const docs = await read(...rows.flatMap(([user, ref]) => [db.doc(`verifications/${user}`), ref]));
  return new Set(rows.filter((_, i) => holds(docs[i * 2].data(), docs[i * 2 + 1].data())).map(([user]) => user));
}

module.exports = {
  verifiedAmong,
  callables: ({options, uid, validUid, input}) => {
    const db = getFirestore(), refOf = user => db.doc(`verifications/${user}`);
    const profileOf = async user => (await db.doc(`profiles/${user}`).get()).data();
    async function reviewer(request, keys) {
      const user = uid(request);
      input(request.data, keys);
      await administrator(user);
      return user;
    }
    const heavy = {...options, memory: '1GiB', timeoutSeconds: 60};
    return {
      getVerification: onCall(options, async request => {
        const user = uid(request);
        input(request.data, []);
        const mine = (await refOf(user).get()).data();
        if (mine?.status !== 'verified') return {status: ['waiting', 'rejected'].includes(mine?.status) ? mine.status : 'none',
          ...(mine?.status === 'rejected' ? {reason: mine.reason} : {})};
        const marked = await verifiedAmong((...refs) => db.getAll(...refs), [[user, await profileOf(user)]]);
        return {status: marked.has(user) ? 'verified' : 'changed'};
      }),
      startVerification: onCall({...options, memory: '512MiB', timeoutSeconds: 60}, async request => {
        const user = uid(request);
        input(request.data, []);
        const profile = await profileOf(user), url = firstPhoto(profile);
        // Without an approved photo with a face there is nothing to compare.
        if (!url || await checkPhoto(url, user).then(check => check.status, () => null) !== 'ok') refuse('photo');
        const marked = await verifiedAmong((...refs) => db.getAll(...refs), [[user, profile]]);
        const pose = {fingers: randomInt(1, 6), place: PLACES[randomInt(PLACES.length)]};
        await db.runTransaction(async tx => {
          const before = (await tx.get(refOf(user))).data();
          if (before?.status === 'waiting') refuse('waiting');
          if (marked.has(user)) refuse('verified');
          tx.set(refOf(user), {status: 'started', pose, startedAt: Date.now()});
        });
        return {pose};
      }),
      submitVerification: onCall(heavy, async request => {
        const user = uid(request), {data} = request;
        input(data, ['selfie']);
        if (typeof data.selfie !== 'string' || !data.selfie || data.selfie.length > 2.8 * 1024 * 1024) throw new HttpsError('invalid-argument', 'Invalid selfie');
        const open = doc => { if (doc?.status !== 'started' || Date.now() - doc.startedAt > MINUTES * 60e3) refuse('expired'); return doc; };
        const given = open((await refOf(user).get()).data());
        if (!await withinDay(user)) throw new HttpsError('resource-exhausted', 'Too many checks', {reason: 'limit'});
        const bytes = await sharp(Buffer.from(data.selfie, 'base64'), {limitInputPixels: 50e6}).rotate()
          .resize({width: 1280, height: 1280, fit: 'inside', withoutEnlargement: true}).flatten().jpeg({quality: 85}).toBuffer().catch(() => null);
        if (!bytes) throw new HttpsError('invalid-argument', 'Invalid selfie');
        let answer, verdict;
        try { answer = await annotate(bytes); verdict = judge(answer); }
        catch (error) { logger.error('Selfie check failed', {cause: error.message}); throw new HttpsError('unavailable', 'Try again'); }
        if (verdict.status !== 'ok' || answer.faceAnnotations.length !== 1) refuse('face');
        await selfieFile(user).save(bytes, {resumable: false, metadata: {contentType: 'image/jpeg', cacheControl: 'private, no-store'}});
        try {
          await db.runTransaction(async tx => {
            const now = open((await tx.get(refOf(user))).data());
            if (now.startedAt !== given.startedAt) refuse('expired');
            tx.set(refOf(user), {status: 'waiting', pose: now.pose, selfie: sha(bytes), submittedAt: Date.now()});
          });
        } catch (error) {
          // Another request may have put its own selfie there and be waiting.
          if ((await refOf(user).get()).data()?.status !== 'waiting') await selfieFile(user).delete({ignoreNotFound: true});
          throw error;
        }
        return {status: 'waiting'};
      }),

      getVerificationReviews: onCall(options, async request => {
        await reviewer(request, []);
        const all = (await db.collection('verifications').where('status', '==', 'waiting').limit(200).get()).docs
          .sort((a, b) => a.data().submittedAt - b.data().submittedAt);
        const page = all.slice(0, PAGE);
        const profiles = page.length ? await db.getAll(...page.map(doc => db.doc(`profiles/${doc.id}`))) : [];
        return {total: all.length, items: page.map((doc, i) => {
          const profile = profiles[i].data(), {displayName} = profile ?? {};
          return {uid: doc.id, pose: doc.data().pose, name: typeof displayName === 'string' ? displayName : null, age: currentAge(profile, null)};
        })};
      }),
      // Everything needed for one comparison; null when it no longer waits.
      getVerificationReview: onCall(heavy, async request => {
        await reviewer(request, ['uid']);
        const user = request.data.uid;
        if (!validUid(user)) throw new HttpsError('invalid-argument', 'Invalid member');
        const waiting = (await refOf(user).get()).data();
        if (waiting?.status !== 'waiting') return {selfie: null, photos: []};
        const small = async bytes => (await sharp(bytes, {limitInputPixels: 50e6}).rotate()
          .resize({width: 1000, height: 1000, fit: 'inside', withoutEnlargement: true}).flatten().jpeg({quality: 82}).toBuffer()).toString('base64');
        const urls = (await profileOf(user))?.photoUrls, photos = [];
        for (const url of (Array.isArray(urls) ? urls : []).slice(0, 6)) {
          const check = await checkPhoto(url, user).catch(() => null);
          if (check?.status === 'ok') photos.push({sha: sha(check.bytes), bytes: await small(check.bytes)});
        }
        const [bytes] = await selfieFile(user).download().catch(error => { throw new HttpsError('unavailable', error.code === 404 ? 'Selfie missing' : 'Selfie unavailable'); });
        if (sha(bytes) !== waiting.selfie) throw new HttpsError('unavailable', 'Selfie changed');
        return {selfie: {sha: waiting.selfie, bytes: await small(bytes)}, photos};
      }),
      // `selfie` and `photos` name what was on the screen, so nothing that was
      // added or replaced since is covered by the decision.
      decideVerification: onCall(options, async request => {
        const by = await reviewer(request, ['uid', 'selfie', 'photos', 'reason']), {data} = request;
        const {uid: user, selfie, photos, reason = null} = data;
        if (!validUid(user) || !isSha(selfie) || !Array.isArray(photos) || photos.length > 6 || !photos.every(isSha) ||
            (reason !== null && !REASONS.includes(reason)) || (reason === null && !photos.length)) throw new HttpsError('invalid-argument', 'Invalid decision');
        await db.runTransaction(async tx => {
          const now = (await tx.get(refOf(user))).data();
          if (now?.status !== 'waiting' || now.selfie !== selfie) refuse('changed');
          tx.set(refOf(user), {...(reason === null ? {status: 'verified', photos} : {status: 'rejected', reason}), decidedAt: FieldValue.serverTimestamp(), decidedBy: by});
        });
        await selfieFile(user).delete({ignoreNotFound: true});
        return {done: true};
      }),
    };
  },
};
