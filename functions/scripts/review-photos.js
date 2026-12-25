'use strict';
// Photos waiting for a person, without the app's own review screen. Signed in
// with administrator credentials:
//   GCLOUD_PROJECT=<project> node scripts/review-photos.js                 (list)
//   GCLOUD_PROJECT=<project> node scripts/review-photos.js --approve <id>
//   GCLOUD_PROJECT=<project> node scripts/review-photos.js --reject <id>
// Open the listed path in the Firebase console, under Storage, to look at one.
const {initializeApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {waiting, decide} = require('../photo-review');

if (!process.env.GCLOUD_PROJECT) throw Error('Set GCLOUD_PROJECT');
initializeApp({projectId: process.env.GCLOUD_PROJECT});
const [action, id] = process.argv.slice(2);
if (action && (!['--approve', '--reject'].includes(action) || !id)) throw Error('Use --approve <id> or --reject <id>');
(action ? decide(getFirestore(), id, action.slice(2)).then(() => 'Done')
  : waiting(getFirestore()).then(items => items.map(({id, uid, path, reason}) => ({id, uid, path, reason}))))
  .then(result => console.log(result), error => { console.error(error.message); process.exitCode = 1; });
