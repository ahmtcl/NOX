'use strict';
const {test,before,beforeEach,after}=require('node:test');
const assert=require('node:assert/strict');
const {initializeApp,deleteApp}=require('firebase-admin/app');
const {getFirestore,Timestamp}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {getStorage}=require('firebase-admin/storage');
const project='demo-nox';
if(process.env.GCLOUD_PROJECT!==project || !process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST || !process.env.FIREBASE_STORAGE_EMULATOR_HOST) throw Error('Demo Auth/Firestore/Functions/Storage emulators required');
const app=initializeApp({projectId:project,storageBucket:`${project}.appspot.com`});
const db=getFirestore(app),auth=getAuth(app),tokens={},ref=db.doc('discoverySessions/a_b'),privateRef=ref.collection('serverPrivate').doc('reveal');
const time=Timestamp.fromMillis(1000);
// Turned 28 on 1 January this year, whatever day the test runs.
const born=Timestamp.fromDate(new Date(Date.UTC(new Date().getUTCFullYear()-28,0,1)));
async function say(user,count,from=0) {for(let i=from;i<from+count;i++) await db.doc(`discoveryConversations/discovery_a_b/messages/${user}${i}`).set({senderUid:user,text:'Merhaba'});}
const fresh={userAUid:'a',userBUid:'b',status:'hiddenChat',questionIds:['character_001','lifestyle_001','connection_001'],currentQuestionIndex:2,userAWantsReveal:false,userBWantsReveal:false,createdAt:time,updatedAt:time};
const photo=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGNoAAAAggCBd81ytgAAAABJRU5ErkJggg==','base64');
async function call(name,user,data={sessionId:'a_b'}) {
  const r=await fetch(`http://127.0.0.1:5001/${project}/europe-west1/${name}`,{method:'POST',headers:{'Content-Type':'application/json',...(user ? {Authorization:`Bearer ${tokens[user] ?? user}`} : {})},body:JSON.stringify({data})});
  return {status:r.status,...await r.json()};
}
function ok(r) {assert.equal(r.status,200,JSON.stringify(r));return r.result;}
const core=({requested,revealed})=>({requested,revealed});
function denied(r) {assert.equal(r.status,403,JSON.stringify(r));}
async function read(path,user,method='GET',body) {
  return fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${project}/databases/(default)/documents/${path}`,{method,headers:{Authorization:`Bearer ${tokens[user]}`,'Content-Type':'application/json'},body:body ? JSON.stringify(body) : undefined});
}
before(async()=>{
  for(const user of ['a','b','x']) {
    try {await auth.createUser({uid:user,email:`${user}@test.invalid`,password:'EmulatorPass123!'});} catch(e) {if(!['auth/uid-already-exists','auth/email-already-exists'].includes(e.code)) throw e;}
    const r=await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:`${user}@test.invalid`,password:'EmulatorPass123!',returnSecureToken:true})});
    const data=await r.json();assert.equal(data.localId,user);tokens[user]=data.idToken;
  }
  await getStorage(app).bucket().file('users/b/photo.png').save(photo,{metadata:{contentType:'image/png'}});
});
beforeEach(async()=>{
  const r=await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`,{method:'DELETE'});assert.equal(r.status,200);
  await ref.set(fresh);
  await db.doc('profiles/a').set({uid:'a',displayName:'Ece',photoUrls:[]});
  await db.doc('profiles/b').set({uid:'b',displayName:'Deniz',age:28,city:'İstanbul',bio:'Kitap ve müzik',photoUrls:[`gs://${project}.appspot.com/users/b/photo.png`],birthDate:born,personalAnswer:'secret'});
  await db.doc('publicProfiles/b').set({uid:'b',displayName:'Deniz',bio:'private bio',photoUrls:['https://secret-token.invalid'],age:28,discoveryEnabled:true});
});
after(()=>deleteApp(app));
test('unilateral request is hidden in document reads, public snapshots and callable responses',async()=>{
  const original=(await ref.get()).data();
  assert.deepEqual(core(ok(await call('requestProfileReveal','a'))),{requested:true,revealed:false});
  assert.deepEqual((await ref.get()).data(),original);
  assert.deepEqual(core(ok(await call('getProfileRevealState','b'))),{requested:false,revealed:false});
  assert.equal((await read('discoverySessions/a_b','b')).status,200);
  for(const user of ['a','b','x']) assert.equal((await read('discoverySessions/a_b/serverPrivate/reveal',user)).status,403);
  const list=ok(await call('listDiscoverySessions','b',{}));
  assert.equal(list.sessions[0].userAWantsReveal,false);assert.equal(list.sessions[0].userBWantsReveal,false);
});
test('second independent consent reveals atomically and repeated calls are idempotent',async()=>{
  ok(await call('requestProfileReveal','a'));
  assert.deepEqual(core(ok(await call('requestProfileReveal','b'))),{requested:true,revealed:true});
  const saved=(await ref.get()).data();assert.equal(saved.status,'revealed');
  for(const user of ['a','b']) assert.deepEqual(core(ok(await call('getProfileRevealState',user))),{requested:true,revealed:true});
  ok(await call('requestProfileReveal','a'));ok(await call('requestProfileReveal','b'));
  assert.deepEqual((await ref.get()).data(),saved);
  assert.deepEqual((await privateRef.get()).data(),{userAWantsReveal:true,userBWantsReveal:true});
});
test('simultaneous requests preserve a single mutual result',async()=>{
  (await Promise.all(['a','b','a','b'].map(user=>call('requestProfileReveal',user)))).forEach(ok);
  assert.equal((await ref.get()).data().status,'revealed');
  assert.deepEqual(core(ok(await call('getProfileRevealState','a'))),{requested:true,revealed:true});
});
test('repeated unilateral consent does not rewrite records or public timestamps',async()=>{
  ok(await call('requestProfileReveal','a'));const saved=(await privateRef.get()).data();
  for(let i=0;i<3;i++) assert.deepEqual(core(ok(await call('requestProfileReveal','a'))),{requested:true,revealed:false});
  assert.deepEqual((await privateRef.get()).data(),saved);assert.deepEqual((await ref.get()).data(),fresh);
});
test('forged actor, third party, unauthenticated caller and unknown session are denied',async()=>{
  denied(await call('requestProfileReveal','x'));assert.equal((await call('requestProfileReveal',null)).status,401);
  for(const extra of [{userUid:'b'},{userBWantsReveal:true},{status:'revealed'}]) assert.equal((await call('requestProfileReveal','a',{sessionId:'a_b',...extra})).status,400);
  denied(await call('requestProfileReveal','a',{sessionId:'a_x'}));assert.equal((await privateRef.get()).exists,false);
  assert.equal((await read('discoverySessions/a_b','x')).status,403);
});
for(const direction of ['a_b','b_a']) test(`block ${direction} denies requests and protected profile/photo`,async()=>{
  ok(await call('requestProfileReveal','a'));await db.doc(`blocks/${direction}`).set({blockerUid:direction[0],blockedUid:direction[2]});
  for(const user of ['a','b']) for(const name of ['requestProfileReveal','getProfileRevealState','getRevealedProfile']) denied(await call(name,user));
  assert.equal((await ref.get()).data().status,'hiddenChat');
  await ref.update({status:'revealed',userAWantsReveal:true,userBWantsReveal:true});
  denied(await call('getRevealedPhoto','a',{sessionId:'a_b',index:0}));
});
for(const status of ['closed','questions']) test(`${status} cannot reveal`,async()=>{
  await ref.update({status});denied(await call('requestProfileReveal','a'));assert.equal((await privateRef.get()).exists,false);
});
test('direct client writes denied and legacy exposed request fields fail closed',async()=>{
  assert.equal((await read('discoverySessions/a_b','a','PATCH',{fields:{status:{stringValue:'revealed'},userAWantsReveal:{booleanValue:true},userBWantsReveal:{booleanValue:true}}})).status,403);
  assert.equal((await read('discoverySessions/a_b/serverPrivate/reveal','a','PATCH',{fields:{userBWantsReveal:{booleanValue:true}}})).status,403);
  await ref.update({userAWantsReveal:true});assert.equal((await read('discoverySessions/a_b','b')).status,403);
  assert.equal((await call('requestProfileReveal','a')).status,400);
});
test('protected profile/Storage reads denied before reveal; the open API gives the name but no bio or photo',async()=>{
  for(const user of ['a','x']) for(const path of ['profiles/b','publicProfiles/b','private_profiles/b']) assert.equal((await read(path,user)).status,403);
  denied(await call('getRevealedProfile','a'));denied(await call('getRevealedPhoto','a',{sessionId:'a_b',index:0}));
  assert.deepEqual(ok(await call('getAnonymousProfiles','a',{uids:['b']})).profiles,[{uid:'b',displayName:'Deniz',age:28,discoveryEnabled:true,avatar:'womanFringe'}]);
  const url=`http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}/v0/b/${project}.appspot.com/o/users%2Fb%2Fphoto.png?alt=media`;
  assert.equal((await fetch(url,{headers:{Authorization:`Bearer ${tokens.a}`}})).status,403);
});
test('strangers read the public sentence only, and never one with contact details',async()=>{
  const shown=async sentence=>{await db.doc('publicProfiles/b').update({sentence});return ok(await call('getAnonymousProfiles','a',{uids:['b']})).profiles[0];};
  const p=await shown('Kaybolmak en iyi plan.');
  assert.equal(p.sentence,'Kaybolmak en iyi plan.');
  for(const key of ['personalAnswer','bio','gender','birthDate','photoUrls']) assert.ok(!(key in p));
  for(const bad of ['','beni bul @deniz','0532 111 22 33','deniz.com','x'.repeat(101),7]) assert.ok(!('sentence' in await shown(bad)),String(bad));
});
test('women always show a woman and men a man, whatever is stored',async()=>{
  const shown=async(gender,avatar)=>{await db.doc('profiles/b').update({gender});await db.doc('publicProfiles/b').update({avatar});return ok(await call('getAnonymousProfiles','a',{uids:['b']})).profiles[0].avatar;};
  assert.equal(await shown('woman','womanBun'),'womanBun');
  assert.equal(await shown('man','manCap'),'manCap');
  assert.equal(await shown('nonbinary','manCap'),'manCap');
  for(const bad of ['manCap','cat','https://x.test/me.jpg',7]) assert.match(await shown('woman',bad),/^woman/);
  for(const bad of ['womanBun','cat','',7]) assert.match(await shown('man',bad),/^man/);
});
test('bio and the closed answers open for an active, mutual match only; photos never do',async()=>{
  await db.doc('profiles/b').update({weekendStyles:['city'],attractionPreferences:['humor']});
  const seen=async()=>ok(await call('getAnonymousProfiles','a',{uids:['b']})).profiles[0];
  const closed=p=>['bio','weekendStyles','attractionPreferences'].forEach(k=>assert.ok(!(k in p),k));
  const match=db.doc('matches/a_b');
  closed(await seen());
  await match.set({userAUid:'a',userBUid:'b',status:'active'});
  closed(await seen());
  await db.doc('interactions/a_b').set({fromUid:'a',toUid:'b',type:'like'});
  await db.doc('interactions/b_a').set({fromUid:'b',toUid:'a',type:'like'});
  const p=await seen();
  assert.equal(p.bio,'Kitap ve müzik');assert.deepEqual(p.weekendStyles,['city']);assert.deepEqual(p.attractionPreferences,['humor']);
  for(const key of ['photoUrls','birthDate','gender','personalAnswer']) assert.ok(!(key in p),key);
  await match.update({status:'closed'});
  closed(await seen());
});
test('the caller recognises people they blocked, and nobody else gets that view',async()=>{
  const list=async user=>ok(await call('getAnonymousProfiles',user,{uids:[user==='a' ? 'b' : 'a'],blocked:true})).profiles;
  await db.doc('publicProfiles/a').set({uid:'a',age:30,discoveryEnabled:true});
  assert.deepEqual(await list('a'),[]);
  await db.doc('blocks/a_b').set({blockerUid:'a',blockedUid:'b'});
  assert.deepEqual(await list('a'),[{uid:'b',avatar:'womanFringe',displayName:'Deniz'}]);
  assert.deepEqual(await list('b'),[]);
});
test('a name that carries contact details is not shown',async()=>{
  await db.doc('profiles/b').update({displayName:'Deniz 0532 111 22 33'});
  assert.ok(!('displayName' in ok(await call('getAnonymousProfiles','a',{uids:['b']})).profiles[0]));
});
test('mutual reveal releases real permitted profile and bytes, preserving existing conversation/history',async()=>{
  await db.doc('discoveryConversations/discovery_a_b').set({sessionId:'a_b',userAUid:'a',userBUid:'b'});
  await db.doc('discoveryConversations/discovery_a_b/messages/m').set({senderUid:'a',text:'persisted'});
  ok(await call('requestProfileReveal','a'));ok(await call('requestProfileReveal','b'));
  const p=ok(await call('getRevealedProfile','a')).profile;assert.equal(p.displayName,'Deniz');assert.equal(p.photoCount,1);
  assert.equal(ok(await call('getRevealedProfile','b')).profile.displayName,'Ece');
  for(const key of ['photoUrls','birthDate','personalAnswer']) assert.ok(!(key in p));
  assert.deepEqual(Buffer.from(ok(await call('getRevealedPhoto','a',{sessionId:'a_b',index:0})).bytes,'base64'),photo);
  denied(await call('getRevealedProfile','x'));assert.equal((await db.collection('discoveryConversations').get()).size,1);
  assert.equal((await db.doc('discoveryConversations/discovery_a_b/messages/m').get()).data().text,'persisted');
});
test('external URLs, foreign buckets and other owner paths cannot bypass photos',async()=>{
  ok(await call('requestProfileReveal','a'));ok(await call('requestProfileReveal','b'));
  for(const url of ['https://example.com/photo.png',`gs://${project}.appspot.com/users/a/photo.png`,'gs://foreign.appspot.com/users/b/photo.png']) {
    await db.doc('profiles/b').update({photoUrls:[url]});denied(await call('getRevealedPhoto','a',{sessionId:'a_b',index:0}));
  }
});
test('all new gateways require Auth and anonymous pagination remains bounded',async()=>{
  for(const name of ['requestProfileReveal','getProfileRevealState','getRevealedProfile','getRevealedPhoto','getAnonymousProfiles']) {
    assert.equal((await call(name,null)).status,401);
  }
  for(const id of ['c','d']) await db.doc(`publicProfiles/${id}`).set({uid:id,discoveryEnabled:true,age:30,displayName:'protected',photoUrls:['private']});
  const first=ok(await call('getAnonymousProfiles','a',{limit:1}));assert.equal(first.profiles.length,1);assert.equal(first.nextCursor,'b');
  const second=ok(await call('getAnonymousProfiles','a',{limit:1,cursor:first.nextCursor}));assert.equal(second.profiles[0].uid,'c');
  assert.ok(!('displayName' in second.profiles[0]));
  assert.equal((await call('getAnonymousProfiles','a',{limit:31})).status,400);
  assert.equal((await call('getAnonymousProfiles','a',{userUid:'b'})).status,400);
});
test('anonymous discovery listing hides profiles without an adult age',async()=>{
  await db.doc('publicProfiles/c').set({uid:'c',discoveryEnabled:true});
  await db.doc('publicProfiles/d').set({uid:'d',discoveryEnabled:true,age:16});
  const listed=ok(await call('getAnonymousProfiles','a',{limit:30})).profiles.map(p=>p.uid);
  assert.ok(listed.includes('b'));
  assert.ok(!listed.includes('c'));
  assert.ok(!listed.includes('d'));
});
test('closure after mutual reveal denies all protected data and keeps history',async()=>{
  ok(await call('requestProfileReveal','a'));ok(await call('requestProfileReveal','b'));
  await ref.update({status:'closed'});
  for(const name of ['requestProfileReveal','getProfileRevealState','getRevealedProfile']) denied(await call(name,'a'));
  denied(await call('getRevealedPhoto','a',{sessionId:'a_b',index:0}));
});
test('messages never open photos; only both consents do',async()=>{
  await say('a',8);await say('b',8);
  assert.deepEqual(ok(await call('getProfileRevealState','a')),{requested:false,revealed:false});
  denied(await call('getRevealedProfile','a'));
  await db.recursiveDelete(db.collection('discoveryConversations/discovery_a_b/messages'));
  assert.deepEqual(ok(await call('requestProfileReveal','a')),{requested:true,revealed:false});
  // One person's consent never leaks to the other.
  assert.deepEqual(ok(await call('getProfileRevealState','b')),{requested:false,revealed:false});
  denied(await call('getRevealedProfile','a'));
  assert.deepEqual(ok(await call('requestProfileReveal','b')),{requested:true,revealed:true});
  ok(await call('getRevealedProfile','a'));
});
const years=n=>Timestamp.fromDate(new Date(Date.UTC(new Date().getUTCFullYear()-n,0,1)));
async function person(id,age,gender,preferences) {
  await db.doc(`profiles/${id}`).set({uid:id,birthDate:years(age),...(gender ? {gender} : {})});
  // A stale stored age must not win over the birth date.
  await db.doc(`publicProfiles/${id}`).set({uid:id,discoveryEnabled:true,age:20});
  if(preferences) await db.doc(`preferences/${id}`).set({uid:id,...preferences});
}
const listed=async(user,extra={})=>ok(await call('getAnonymousProfiles',user,{limit:30,...extra})).profiles;
test('discovery respects both people\'s gender preference; an old age preference has no effect',async()=>{
  await db.doc('publicProfiles/b').delete();
  await person('a',30,'woman',{preferredGender:'man',preferredAgeRange:[25,40]});
  await person('fits',35,'man',{preferredGender:'woman',preferredAgeRange:[28,80]});
  await person('open',33,'man');
  await person('wrongGender',33,'woman');
  await person('tooOld',55,'man');
  await person('wantsMen',33,'man',{preferredGender:'man'});
  await person('wantsYounger',33,'man',{preferredAgeRange:[18,25]});
  const result=await listed('a');
  assert.deepEqual(result.map(p=>p.uid),['fits','open','tooOld','wantsYounger']);
  assert.equal(result[0].age,35);
  for(const p of result) assert.ok(!('gender' in p) && !('birthDate' in p));
});
test('discovery skips answered people and keeps reading past filtered pages',async()=>{
  await db.doc('publicProfiles/b').delete();
  await person('a',30);
  for(let i=0;i<40;i++) {
    const id=`p${String(i).padStart(2,'0')}`;await person(id,30);
    await db.doc(`interactions/a_${id}`).set({fromUid:'a',toUid:id,type:'pass'});
  }
  await person('z',30);
  const page=ok(await call('getAnonymousProfiles','a',{limit:10}));
  assert.deepEqual(page.profiles.map(p=>p.uid),['z']);assert.equal(page.nextCursor,null);
});
