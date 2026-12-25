'use strict';
// Lets one account open the photo review screen, or takes that away. Signed in
// with administrator credentials:
//   GCLOUD_PROJECT=<project> node scripts/set-admin.js <email or uid>
//   GCLOUD_PROJECT=<project> node scripts/set-admin.js <email or uid> --remove
// The member then signs out and in again to see the new menu row.
const {initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');

async function setAdmin(auth, who, admin) {
  const user = await (who.includes('@') ? auth.getUserByEmail(who) : auth.getUser(who));
  // Anyone can register an address they do not own.
  if (admin && !user.emailVerified) throw Error('This account has not verified its email');
  const {admin: _, ...claims} = user.customClaims ?? {};
  await auth.setCustomUserClaims(user.uid, admin ? {...claims, admin: true} : claims);
  return user.uid;
}
module.exports = {setAdmin};

if (require.main === module) {
  const [who, flag] = process.argv.slice(2);
  if (!process.env.GCLOUD_PROJECT) throw Error('Set GCLOUD_PROJECT');
  if (!who || (flag && flag !== '--remove')) throw Error('Use <email or uid> [--remove]');
  initializeApp({projectId: process.env.GCLOUD_PROJECT});
  setAdmin(getAuth(), who, !flag).then(uid => console.log(`Done: ${uid}`), error => { console.error(error.message); process.exitCode = 1; });
}
