'use strict';
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, FieldValue, FieldPath} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall: onCall} = require('./standing');
const {randomInt} = require('node:crypto');
const bank = require('./question-ids.json');
initializeApp();
const db = getFirestore();
const options = {region:'europe-west1', maxInstances:10, enforceAppCheck:process.env.FUNCTIONS_EMULATOR !== 'true'};
function uid(request) {
  if (!request.auth?.uid) throw new HttpsError('unauthenticated', 'Sign in required');
  return request.auth.uid;
}
function validUid(value) { return typeof value === 'string' && value.length > 0 && value.length <= 128 && !value.includes('/') && value !== '.' && value !== '..'; }
function input(data, keys) {
  if (!data || typeof data !== 'object' || Array.isArray(data) || Object.keys(data).some(k => !keys.includes(k))) throw new HttpsError('invalid-argument','Invalid request');
}
function denied() { throw new HttpsError('permission-denied','Discovery access denied'); }
function serialize(doc) {
  const data = doc.data();
  if (!data || !Array.isArray(data.questionIds) || data.questionIds.length !== 3 || !data.createdAt?.toMillis || !data.updatedAt?.toMillis) throw new HttpsError('failed-precondition','Invalid session data');
  return {id:doc.id,userAUid:data.userAUid,userBUid:data.userBUid,status:data.status,questionIds:data.questionIds,currentQuestionIndex:data.currentQuestionIndex,userAWantsReveal:data.status === 'revealed',userBWantsReveal:data.status === 'revealed',createdAt:data.createdAt.toMillis(),updatedAt:data.updatedAt.toMillis()};
}
exports.startDiscoverySession = onCall(options, async request => {
  const caller = uid(request); const data = request.data;
  input(data,['userAUid','userBUid','recentlyUsedQuestionIds']);
  if (!validUid(data.userAUid) || !validUid(data.userBUid) || data.userAUid === data.userBUid) throw new HttpsError('invalid-argument','Invalid pair');
  const [a,b] = [data.userAUid,data.userBUid].sort();
  if (caller !== a && caller !== b) denied();
  const recent = data.recentlyUsedQuestionIds ?? [];
  if (!Array.isArray(recent) || recent.length > 45 || recent.some(id => typeof id !== 'string' || !Object.values(bank).flat().includes(id))) throw new HttpsError('invalid-argument','Invalid question history');
  const id = `${a}_${b}`; const ref = db.collection('discoverySessions').doc(id);
  await db.runTransaction(async tx => {
    const refs = [ref,db.doc(`matches/${id}`),db.doc(`blocks/${a}_${b}`),db.doc(`blocks/${b}_${a}`),db.doc(`interactions/${a}_${b}`),db.doc(`interactions/${b}_${a}`)];
    const [existing,match,ab,ba,interestAB,interestBA] = await tx.getAll(...refs);
    if (ab.exists || ba.exists) denied();
    const m = match.data();
    if (!match.exists || m.status !== 'active' || m.userAUid !== a || m.userBUid !== b) denied();
    // Existing match creation rules historically lacked participant/ID guards.
    // Verify authoritative reciprocal interests too; never trust client models.
    const interested = (doc,from,to) => doc.exists && doc.data().fromUid === from && doc.data().toUid === to && ['like','specialInterest'].includes(doc.data().type);
    if (!interested(interestAB,a,b) || !interested(interestBA,b,a)) denied();
    if (existing.exists) {
      if (existing.data().userAUid !== a || existing.data().userBUid !== b) denied();
      return;
    }
    const questionIds = Object.values(bank).map(ids => { const unused = ids.filter(q => !recent.includes(q)); const choices = unused.length ? unused : ids; return choices[randomInt(choices.length)]; });
    tx.create(ref,{userAUid:a,userBUid:b,status:'questions',questionIds,currentQuestionIndex:0,userAWantsReveal:false,userBWantsReveal:false,createdAt:FieldValue.serverTimestamp(),updatedAt:FieldValue.serverTimestamp()});
  });
  // Recheck access on the response read, including a block committed meanwhile.
  return db.runTransaction(async tx => {
    const [doc,ab,ba] = await tx.getAll(ref,db.doc(`blocks/${a}_${b}`),db.doc(`blocks/${b}_${a}`));
    if (ab.exists || ba.exists || doc.data()?.userAUid !== a || doc.data()?.userBUid !== b) denied();
    return {session:serialize(doc)};
  });
});
exports.listDiscoverySessions = onCall(options, async request => {
  const caller = uid(request); const data = request.data;
  input(data,['limit','cursor']);
  const limit = data.limit ?? 30, cursor = data.cursor ?? null;
  if (!Number.isInteger(limit) || limit < 1 || limit > 50 || (cursor !== null && (typeof cursor !== 'string' || cursor.length > 260 || cursor.includes('/')))) throw new HttpsError('invalid-argument','Invalid page');
  // Read a bounded participant-only page. Cursor advances over blocked rows too.
  return db.runTransaction(async tx => {
    const queries = ['userAUid','userBUid'].map(field => {
      let q = db.collection('discoverySessions').where(field,'==',caller).orderBy(FieldPath.documentId()).limit(limit + 1);
      return cursor === null ? q : q.startAfter(cursor);
    });
    const pages = await Promise.all(queries.map(q => tx.get(q)));
    const docs = [...new Map(pages.flatMap(p=>p.docs).map(d=>[d.id,d])).values()];
    // Use Firestore's document-ID order (UTF-8) for merging both queries.
    docs.sort((a,b)=>Buffer.compare(Buffer.from(a.id),Buffer.from(b.id)));
    const candidates = docs.slice(0,limit);
    const sessions = [];
    for (const doc of candidates) {
      const s = doc.data();
      if (s.userAUid !== caller && s.userBUid !== caller) denied();
      if (!validUid(s.userAUid) || !validUid(s.userBUid) || doc.id !== `${s.userAUid}_${s.userBUid}` || s.userAUid >= s.userBUid) throw new HttpsError('failed-precondition','Invalid session data');
      const [ab,ba] = await tx.getAll(db.doc(`blocks/${s.userAUid}_${s.userBUid}`),db.doc(`blocks/${s.userBUid}_${s.userAUid}`));
      if (!ab.exists && !ba.exists) sessions.push(serialize(doc));
    }
    return {sessions,nextCursor:docs.length > limit ? candidates.at(-1).id : null};
  });
});

Object.assign(exports, require('./reveal'));
const membership = require('./membership')({options, uid, input});
Object.assign(exports, membership.callables);
Object.assign(exports, require('./normal-chat')({options, uid, validUid, input, membership}));
Object.assign(exports, require('./incoming')({options, uid, validUid, input}));
Object.assign(exports, require('./discovery-photo')({options, uid, validUid, input}));
Object.assign(exports, require('./photo-check').callables({options, uid, input}));
Object.assign(exports, require('./photo-review').callables({options, uid, input}));
Object.assign(exports, require('./verification').callables({options, uid, validUid, input}));
const account = require('./account')({options, uid, validUid, input});
Object.assign(exports, account.callables);
Object.assign(exports, require('./members')({options, uid, validUid, input, erase: account.erase}));
Object.assign(exports, require('./reports')({options, uid, validUid, input}));
Object.assign(exports, require('./inbox')({options}));
Object.assign(exports, require('./visibility').callables({options, uid, input}));
Object.assign(exports, require('./trip').callables({options, uid, input}));
Object.assign(exports, require('./voice').callables({options, uid, input}));
Object.assign(exports, require('./push').callables({options, uid, input}));
Object.assign(exports, require('./standing').callables({options, uid, input}));
Object.assign(exports, require('./age').callables({options, uid, input}));
