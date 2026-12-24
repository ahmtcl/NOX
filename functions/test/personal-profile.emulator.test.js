'use strict';
const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const {initializeApp,deleteApp}=require('firebase-admin/app');
const {getFirestore,Timestamp}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const project='demo-nox';
if(process.env.GCLOUD_PROJECT!==project || !process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) throw Error('Demo emulators required');
const app=initializeApp({projectId:project},'personal-profile-tests');
const db=getFirestore(app),auth=getAuth(app),tokens={};
before(async()=>{
  for(const uid of ['profile-owner','profile-other']) {
    try {await auth.createUser({uid,email:`${uid}@test.invalid`,password:'EmulatorPass123!'});} catch(e) {if(!['auth/uid-already-exists','auth/email-already-exists'].includes(e.code)) throw e;}
    const response=await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:`${uid}@test.invalid`,password:'EmulatorPass123!',returnSecureToken:true})});
    const result=await response.json();assert.equal(result.localId,uid);tokens[uid]=result.idToken;
  }
  const time=Timestamp.fromMillis(1000);
  await db.doc('profiles/profile-owner').set({uid:'profile-owner',displayName:'Original',personalAnswer:'Private',createdAt:time,updatedAt:time,photoUrls:['gs://demo-nox.appspot.com/users/profile-owner/photo.png']});
  await db.doc('publicProfiles/profile-owner').set({uid:'profile-owner',photoUrls:['private-reference']});
});
after(()=>deleteApp(app));
async function request(path,uid,method='GET',body) {
  return fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${project}/databases/(default)/documents/${path}`,{method,headers:{'Content-Type':'application/json',...(uid?{Authorization:`Bearer ${tokens[uid]}`}:{})},body:body?JSON.stringify(body):undefined});
}
test('owner reads and edits existing private profile without changing photos or creation time',async()=>{
  assert.equal((await request('profiles/profile-owner','profile-owner')).status,200);
  const original=(await db.doc('profiles/profile-owner').get()).data();
  const r=await request('profiles/profile-owner?updateMask.fieldPaths=displayName&updateMask.fieldPaths=personalAnswer','profile-owner','PATCH',{fields:{displayName:{stringValue:'Updated'},personalAnswer:{stringValue:'Updated answer'}}});
  assert.equal(r.status,200,await r.text());
  const next=(await db.doc('profiles/profile-owner').get()).data();
  assert.equal(next.displayName,'Updated');assert.equal(next.personalAnswer,'Updated answer');
  assert.deepEqual(next.photoUrls,original.photoUrls);assert.deepEqual(next.createdAt,original.createdAt);
});
test('owner may store a short sentence but not a long one or another type',async()=>{
  const save=(collection,sentence)=>request(`${collection}/profile-owner?updateMask.fieldPaths=sentence`,'profile-owner','PATCH',{fields:{sentence}});
  for(const collection of ['profiles','publicProfiles']) {
    assert.equal((await save(collection,{stringValue:'Kaybolmak en iyi plan.'})).status,200,collection);
    assert.equal((await save(collection,{stringValue:'x'.repeat(101)})).status,403,collection);
    assert.equal((await save(collection,{integerValue:'7'})).status,403,collection);
  }
});
test('owner may only pick an avatar from the list',async()=>{
  const save=(collection,avatar)=>request(`${collection}/profile-owner?updateMask.fieldPaths=avatar`,'profile-owner','PATCH',{fields:{avatar}});
  for(const collection of ['profiles','publicProfiles']) {
    assert.equal((await save(collection,{stringValue:'womanBun'})).status,200,collection);
    assert.equal((await save(collection,{stringValue:'owl'})).status,403,collection);
    assert.equal((await save(collection,{stringValue:'https://x.test/me.jpg'})).status,403,collection);
    assert.equal((await save(collection,{integerValue:'7'})).status,403,collection);
  }
});
test('another user and unauthenticated requests cannot read or edit private profile',async()=>{
  for(const uid of ['profile-other',null]) {
    assert.equal((await request('profiles/profile-owner',uid)).status,403);
    assert.equal((await request('profiles/profile-owner?updateMask.fieldPaths=displayName',uid,'PATCH',{fields:{displayName:{stringValue:'Attack'}}})).status,403);
  }
});
test('owner cannot forge uid or creation timestamp and other user cannot read public photo references',async()=>{
  for(const [field,value] of [['uid',{stringValue:'profile-other'}],['createdAt',{timestampValue:'2026-01-01T00:00:00Z'}]]) {
    assert.equal((await request(`profiles/profile-owner?updateMask.fieldPaths=${field}`,'profile-owner','PATCH',{fields:{[field]:value}})).status,403);
  }
  assert.equal((await request('publicProfiles/profile-owner','profile-other')).status,403);
});
