'use strict';
// Opens interactions, matches and chat after proving that every block record
// has its canonical `blocker_blocked` id. Run once per project, signed in with
// administrator credentials:
//   GCLOUD_PROJECT=<project> node scripts/audit-blocks.js          (report only)
//   GCLOUD_PROJECT=<project> node scripts/audit-blocks.js --apply
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, FieldPath, FieldValue} = require('firebase-admin/firestore');

async function audit(db, apply) {
  const result = {checked: 0, moved: 0, invalid: [], ready: false};
  for (let last = null; ;) {
    let query = db.collection('blocks').orderBy(FieldPath.documentId()).limit(300);
    if (last) query = query.startAfter(last);
    const page = await query.get();
    for (const doc of page.docs) {
      const {blockerUid, blockedUid, createdAt} = doc.data();
      result.checked++;
      if (![blockerUid, blockedUid].every(id => typeof id === 'string' && id && !id.includes('/')) || blockerUid === blockedUid) {
        result.invalid.push(doc.id);
        continue;
      }
      const id = `${blockerUid}_${blockedUid}`;
      if (doc.id === id) continue;
      result.moved++;
      if (!apply) continue;
      // The canonical copy is written in the same step, so protection never lapses.
      const batch = db.batch();
      batch.set(db.doc(`blocks/${id}`), {blockerUid, blockedUid, createdAt: createdAt ?? FieldValue.serverTimestamp()});
      batch.delete(doc.ref);
      await batch.commit();
    }
    if (page.size < 300) break;
    last = page.docs.at(-1).id;
  }
  if (apply && !result.invalid.length) {
    await db.doc('serverSecurity/normalChat').set({canonicalBlocksReady: true}, {merge: true});
    result.ready = true;
  }
  return result;
}
module.exports = {audit};

if (require.main === module) {
  if (!process.env.GCLOUD_PROJECT) throw Error('Set GCLOUD_PROJECT');
  initializeApp({projectId: process.env.GCLOUD_PROJECT});
  audit(getFirestore(), process.argv.includes('--apply')).then(result => {
    console.log(JSON.stringify(result, null, 2));
    if (result.invalid.length) process.exitCode = 1;
  });
}
