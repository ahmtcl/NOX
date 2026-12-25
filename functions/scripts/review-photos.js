'use strict';
// Photos waiting for a person. Signed in with administrator credentials:
//   GCLOUD_PROJECT=<project> node scripts/review-photos.js                 (list)
//   GCLOUD_PROJECT=<project> node scripts/review-photos.js --approve <id>
//   GCLOUD_PROJECT=<project> node scripts/review-photos.js --reject <id>
// Open the listed path in the Firebase console, under Storage, to look at one.
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');

async function waiting(db) {
  return (await db.collection('photoChecks').where('status', '==', 'review').limit(200).get())
    .docs.map(doc => ({id: doc.id, uid: doc.data().uid, path: doc.data().path, reason: doc.data().reason}));
}
async function decide(db, id, approve) {
  const ref = db.doc(`photoChecks/${id}`);
  await db.runTransaction(async tx => {
    const check = (await tx.get(ref)).data();
    if (!check) throw Error('No such photo');
    tx.update(ref, {status: !approve ? 'rejected' : check.faces ? 'ok' : 'noFace', cleared: approve, decidedAt: FieldValue.serverTimestamp()});
  });
}
module.exports = {waiting, decide};

if (require.main === module) {
  if (!process.env.GCLOUD_PROJECT) throw Error('Set GCLOUD_PROJECT');
  initializeApp({projectId: process.env.GCLOUD_PROJECT});
  const [action, id] = process.argv.slice(2);
  if (action && (!['--approve', '--reject'].includes(action) || !id)) throw Error('Use --approve <id> or --reject <id>');
  (action ? decide(getFirestore(), id, action === '--approve').then(() => 'Done') : waiting(getFirestore()))
    .then(result => console.log(result), error => { console.error(error.message); process.exitCode = 1; });
}
