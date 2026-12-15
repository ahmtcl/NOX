'use strict';
const {test,before,beforeEach,after} = require('node:test');
const assert = require('node:assert/strict');
const {initializeApp,deleteApp} = require('firebase-admin/app');
const {getFirestore,Timestamp} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const project = 'demo-nox';
if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST || process.env.GCLOUD_PROJECT !== project) throw Error('Run only under demo-nox Firestore/Auth/Functions emulators');
const app = initializeApp({projectId:project}); const db=getFirestore(app), auth=getAuth(app); const tokens={};
const base = `http://127.0.0.1:5001/${project}/europe-west1`;
async function call(name,user,data) {
  const response=await fetch(`${base}/${name}`,{method:'POST',headers:{'Content-Type':'application/json',...(user ? {Authorization:`Bearer ${tokens[user] ?? user}`} : {})},body:JSON.stringify({data})});
  return {status:response.status,...await response.json()};
}
async function start(user,a='a',b='b',extra={}) { return call('startDiscoverySession',user,{userAUid:a,userBUid:b,...extra}); }
function allowed(response) { assert.equal(response.status,200,JSON.stringify(response)); return response.result; }
function denied(response) { assert.equal(response.status,403,JSON.stringify(response)); assert.equal(response.error.status,'PERMISSION_DENIED'); }
async function match(a='a',b='b',mutual=true) {
  const [first,second]=[a,b].sort(), batch=db.batch(), time=Timestamp.now();
  batch.set(db.doc(`matches/${first}_${second}`),{userAUid:first,userBUid:second,status:'active',createdAt:time,updatedAt:time});
  batch.set(db.doc(`interactions/${a}_${b}`),{fromUid:a,toUid:b,type:'like',createdAt:time,updatedAt:time});
  if(mutual) batch.set(db.doc(`interactions/${b}_${a}`),{fromUid:b,toUid:a,type:'specialInterest',specialInterestReason:'personality',createdAt:time,updatedAt:time});
  await batch.commit();
}
before(async()=>{
  for(const uid of ['a','b','c','x']) {
    try { await auth.createUser({uid,email:`${uid}@test.invalid`,password:'EmulatorPass123!'}); } catch(e) { if(e.code !== 'auth/uid-already-exists' && e.code !== 'auth/email-already-exists') throw e; }
    const r=await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:`${uid}@test.invalid`,password:'EmulatorPass123!',returnSecureToken:true})});
    const data=await r.json(); assert.equal(data.localId,uid,JSON.stringify(data)); tokens[uid]=data.idToken;
  }
});
beforeEach(async()=>{ const r=await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`,{method:'DELETE'}); assert.equal(r.status,200); });
after(()=>deleteApp(app));
test('unauthenticated and forged auth tokens cannot create or list',async()=>{
  for(const user of [null,'forged.token.invalid']) for(const name of ['startDiscoverySession','listDiscoverySessions']) {
    const r=await call(name,user,name==='listDiscoverySessions' ? {} : {userAUid:'a',userBUid:'b'}); assert.equal(r.status,401,JSON.stringify(r));
  }
});
test('missing match and one-sided interest cannot create',async()=>{
  denied(await start('a')); await match('a','b',false); denied(await start('a')); assert.equal((await db.collection('discoverySessions').get()).size,0);
});
test('mutual interest without active match is insufficient',async()=>{
  await match(); await db.doc('matches/a_b').delete(); denied(await start('a'));
  await db.doc('matches/a_b').set({userAUid:'a',userBUid:'b',status:'closed'}); denied(await start('a'));
});
test('forged match participant fields and foreign pairs are rejected',async()=>{
  await match(); denied(await start('x')); denied(await start('a','b','c'));
  await db.doc('matches/a_b').update({userBUid:'x'}); denied(await start('a'));
});
test('only server chooses state, participant identity and questions',async()=>{
  await match(); for(const extra of [{status:'revealed'},{userUid:'x'},{sessionId:'x_y'},{questionIds:['x','y','z']}]) assert.equal((await start('a','a','b',extra)).status,400);
  const result=allowed(await start('a')).session; assert.equal(result.id,'a_b'); assert.equal(result.status,'questions'); assert.equal(result.currentQuestionIndex,0); assert.equal(result.userAWantsReveal,false); assert.equal(result.userBWantsReveal,false);
  const bank=require('../question-ids.json'); assert.equal(result.questionIds.length,3); Object.values(bank).forEach((ids,i)=>assert.ok(ids.includes(result.questionIds[i])));
});
test('concurrent participants create exactly one canonical session',async()=>{
  await match(); const results=await Promise.all(Array.from({length:6},(_,i)=>start(i%2 ? 'a' : 'b',i%2 ? 'a' : 'b',i%2 ? 'b' : 'a')));
  const first=allowed(results[0]).session; results.forEach(r=>assert.deepEqual(allowed(r).session,first)); assert.equal((await db.collection('discoverySessions').get()).size,1);
});
test('existing progressed and closed sessions are reused without overwrite',async()=>{
  await match(); const first=allowed(await start('a')).session;
  await db.doc('discoverySessions/a_b').update({status:'hiddenChat',currentQuestionIndex:2}); const chat=allowed(await start('b')).session; assert.equal(chat.status,'hiddenChat'); assert.deepEqual(chat.questionIds,first.questionIds); assert.equal(chat.createdAt,first.createdAt);
  await db.doc('discoverySessions/a_b').update({status:'closed'}); assert.equal(allowed(await start('a')).session.status,'closed');
});
for(const direction of ['a_b','b_a']) test(`block ${direction} rejects create/resume and filters list`,async()=>{
  await match(); await db.doc(`blocks/${direction}`).set({blockerUid:direction[0],blockedUid:direction[2]}); denied(await start('a')); denied(await start('b'));
  await db.doc(`blocks/${direction}`).delete(); allowed(await start('a')); await db.doc(`blocks/${direction}`).set({blockerUid:direction[0],blockedUid:direction[2]}); denied(await start('a')); denied(await start('b'));
  assert.deepEqual(allowed(await call('listDiscoverySessions','a',{})).sessions,[]); assert.deepEqual(allowed(await call('listDiscoverySessions','b',{})).sessions,[]);
});
test('multiple pairs and bounded pagination expose only caller sessions',async()=>{
  for(const pair of [['a','b'],['a','c'],['b','c']]) { await match(...pair); allowed(await start(pair[0],...pair)); }
  const first=allowed(await call('listDiscoverySessions','a',{limit:1})); assert.equal(first.sessions.length,1); assert.ok(first.nextCursor);
  const second=allowed(await call('listDiscoverySessions','a',{limit:1,cursor:first.nextCursor})); assert.equal(second.sessions.length,1); assert.notEqual(first.sessions[0].id,second.sessions[0].id); assert.equal(second.nextCursor,null);
  assert.deepEqual(allowed(await call('listDiscoverySessions','x',{})).sessions,[]);
  assert.equal((await call('listDiscoverySessions','x',{userUid:'a'})).status,400);
  assert.equal((await call('listDiscoverySessions','a',{limit:51})).status,400);
  const all=allowed(await call('listDiscoverySessions','a',{})).sessions; assert.equal(all.length,2); all.forEach(s=>{assert.ok(s.userAUid==='a'||s.userBUid==='a'); assert.ok(!('photoUrls' in s)); assert.ok(!('displayName' in s));});
});
test('blocked cursor page advances without losing later visible sessions',async()=>{
  await match('a','b'); allowed(await start('a')); await match('a','c'); allowed(await start('a','a','c')); await db.doc('blocks/b_a').set({blockerUid:'b',blockedUid:'a'});
  const page=allowed(await call('listDiscoverySessions','a',{limit:1})); assert.deepEqual(page.sessions,[]); assert.ok(page.nextCursor); const next=allowed(await call('listDiscoverySessions','a',{limit:1,cursor:page.nextCursor})); assert.equal(next.sessions[0].id,'a_c');
});
test('recent IDs reuse the existing category selector contract',async()=>{
  await match(); const ids=require('../question-ids.json'); const recent=Object.values(ids).map(x=>x[0]); const result=allowed(await start('a','a','b',{recentlyUsedQuestionIds:recent})); result.session.questionIds.forEach(q=>assert.ok(!recent.includes(q)));
  assert.equal((await start('a','a','b',{recentlyUsedQuestionIds:['new-bank-id']})).status,400);
});
