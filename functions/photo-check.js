'use strict';
const {createHash} = require('node:crypto');
const {applicationDefault} = require('firebase-admin/app');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {onCall} = require('firebase-functions/v2/https');
const {onDocumentCreated} = require('firebase-functions/v2/firestore');
const {logger} = require('firebase-functions/v2');
const sharp = require('sharp');
const {photoFile, readPhoto} = require('./photo-file');

// Every photo is judged once before anyone but its owner sees it. The verdict
// belongs to the exact bytes, so replacing the file asks for a new one.
//   ok        may be shown anywhere its owner agreed to
//   noFace    only after the mutual reveal, never to strangers
//   review    hidden until a person decides (photo-review.js)
//   rejected  hidden
//   pending   could not be judged yet; hidden, tried again next time
const DAILY = 40;
const PHOTO_REASONS = ['inappropriatePhoto', 'fakeProfile'];
const LEVELS = ['UNKNOWN', 'VERY_UNLIKELY', 'UNLIKELY', 'POSSIBLE', 'LIKELY', 'VERY_LIKELY'];
const emulator = () => process.env.FUNCTIONS_EMULATOR === 'true';
const sha = value => createHash('sha256').update(value).digest('hex');
const checkRef = (url, owner) => getFirestore().doc(`photoChecks/${sha(photoFile(url, owner).name)}`);

async function annotate(bytes) {
  // Tests and local runs never send a picture anywhere.
  if (emulator()) {
    const given = (await getFirestore().doc('serverSecurity/photoTest').get()).data()?.response;
    if (given === 'down') throw Error('Vision unavailable');
    return given ?? {safeSearchAnnotation: {adult: 'VERY_UNLIKELY', violence: 'VERY_UNLIKELY', racy: 'UNLIKELY'}, faceAnnotations: [{}]};
  }
  const {access_token: token} = await applicationDefault().getAccessToken();
  const reply = await fetch('https://vision.googleapis.com/v1/images:annotate', {
    method: 'POST', signal: AbortSignal.timeout(15000),
    headers: {Authorization: `Bearer ${token}`, 'Content-Type': 'application/json', 'x-goog-user-project': process.env.GCLOUD_PROJECT},
    body: JSON.stringify({requests: [{image: {content: bytes.toString('base64')},
      features: [{type: 'SAFE_SEARCH_DETECTION'}, {type: 'FACE_DETECTION', maxResults: 5}]}]})});
  if (!reply.ok) throw Error(`Vision ${reply.status}`);
  return (await reply.json()).responses?.[0];
}

function judge(answer) {
  const safe = answer?.safeSearchAnnotation;
  const level = name => LEVELS.indexOf(safe?.[name]);
  // An unknown level must never pass as harmless.
  if (answer?.error || ['adult', 'violence', 'racy'].some(name => level(name) < 1)) throw Error('Vision gave no verdict');
  if (level('adult') >= 4 || level('violence') >= 4) return {status: 'rejected', reason: 'unsafe'};
  if (level('racy') === 5 || (level('racy') === 4 && level('adult') === 3)) return {status: 'review', reason: 'unsure'};
  return {status: answer.faceAnnotations?.length ? 'ok' : 'noFace', reason: null};
}

// 64 brighter/darker steps survive resizing and recompression, so the same
// picture is recognised when someone else uploads it.
async function fingerprint(bytes) {
  const {data} = await sharp(bytes, {limitInputPixels: 50e6}).rotate().greyscale().resize(9, 8, {fit: 'fill'}).raw().toBuffer({resolveWithObject: true});
  let bits = 0n;
  for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) bits = bits << 1n | (data[y * 9 + x] > data[y * 9 + x + 1] ? 1n : 0n);
  return bits.toString(16).padStart(16, '0');
}
const parts = print => [0, 1, 2, 3].map(i => `${i}${print.slice(i * 4, i * 4 + 4)}`);
function distance(a, b) {
  let bits = BigInt(`0x${a}`) ^ BigInt(`0x${b}`), n = 0;
  for (; bits; bits >>= 1n) n += Number(bits & 1n);
  return n;
}
// A flat picture has almost no steps and would look like every other one.
const telling = print => { const n = distance(print, '0'); return n >= 8 && n <= 56; };

async function knownElsewhere(print, owner, faces) {
  if (!telling(print)) return null;
  const alike = (await getFirestore().collection('photoChecks').where('parts', 'array-contains-any', parts(print)).limit(200).get())
    .docs.map(doc => doc.data()).filter(doc => distance(doc.print, print) <= 5);
  if (alike.some(doc => ['review', 'rejected'].includes(doc.status))) return 'seenBefore';
  return faces && alike.some(doc => doc.uid !== owner) ? 'duplicate' : null;
}

// Uploading over and over must not run up the bill.
function withinDay(owner) {
  const db = getFirestore(), ref = db.doc(`photoLimits/${owner}`), day = new Date().toISOString().slice(0, 10);
  return db.runTransaction(async tx => {
    const last = (await tx.get(ref)).data(), count = last?.day === day ? last.count : 0;
    if (count >= DAILY) return false;
    tx.set(ref, {day, count: count + 1});
    return true;
  });
}

async function checkPhoto(url, owner) {
  const bytes = await readPhoto(url, owner), ref = checkRef(url, owner), content = sha(bytes);
  const before = (await ref.get()).data();
  if (before?.sha === content) return {status: before.status, bytes};
  try {
    if (!await withinDay(owner)) return {status: 'pending', bytes};
    // A file that is no picture stays one however often it is tried.
    const print = await fingerprint(bytes).catch(() => null);
    const answer = print ? await annotate(bytes) : null;
    let verdict = print ? judge(answer) : {status: 'rejected', reason: 'unreadable'};
    const faces = answer?.faceAnnotations?.length ?? 0;
    const known = verdict.status === 'rejected' ? null : await knownElsewhere(print, owner, faces > 0);
    if (known) verdict = {status: 'review', reason: known};
    const status = await getFirestore().runTransaction(async tx => {
      const now = (await tx.get(ref)).data();
      // Someone else judged or held the same bytes meanwhile.
      if (now?.sha === content) return now.status;
      tx.set(ref, {uid: owner, url, path: photoFile(url, owner).name, sha: content, print, parts: print && telling(print) ? parts(print) : [],
        faces, ...verdict, cleared: false, checkedAt: FieldValue.serverTimestamp()});
      return verdict.status;
    });
    return {status, bytes};
  } catch (error) {
    // Without a verdict the photo stays closed.
    logger.error('Photo check failed', {cause: error.message});
    return {status: 'pending', bytes};
  }
}

module.exports = {
  annotate, checkPhoto, checkRef, judge, withinDay,
  callables: ({options, uid, input}) => ({
    // How the caller's own photos were judged, in profile order.
    getPhotoChecks: onCall({...options, memory: '512MiB', timeoutSeconds: 60}, async request => {
      const user = uid(request);
      input(request.data, []);
      const urls = (await getFirestore().doc(`profiles/${user}`).get()).data()?.photoUrls;
      const checks = [];
      for (const url of (Array.isArray(urls) ? urls : []).slice(0, 6))
        checks.push(await checkPhoto(url, user).then(check => check.status, () => 'pending'));
      return {checks};
    }),
    // A report about photos hides them until a person has looked, but only
    // when the reporter has really seen them.
    holdReportedPhotos: onDocumentCreated({document: 'reports/{id}', region: options.region, maxInstances: options.maxInstances, retry: true}, async event => {
      const {reporterUid: from, reportedUid: to, reason} = event.data?.data() ?? {};
      if (!PHOTO_REASONS.includes(reason) || typeof from !== 'string' || typeof to !== 'string' || !from || !to || `${from}${to}`.includes('/')) return;
      const db = getFirestore(), pair = [from, to].sort().join('_');
      const [consent, guess, profile] = await db.getAll(db.doc(`discoverySessions/${pair}/serverPrivate/reveal`),
        db.doc(`photoGuesses/${from}_${to}`), db.doc(`profiles/${to}`));
      const revealed = consent.data()?.userAWantsReveal === true && consent.data()?.userBWantsReveal === true;
      const urls = Array.isArray(profile.data()?.photoUrls) ? profile.data().photoUrls : [];
      const seen = revealed ? urls : guess.data()?.open === true ? urls.slice(0, 1) : [];
      for (const url of seen) {
        let ref;
        try { ref = checkRef(url, to); } catch (_) { continue; }
        await db.runTransaction(async tx => {
          const check = (await tx.get(ref)).data();
          // What a person has cleared stays open.
          if (check && !check.cleared && ['ok', 'noFace'].includes(check.status)) tx.update(ref, {status: 'review', reason: 'reported'});
        });
      }
    }),
  }),
};
