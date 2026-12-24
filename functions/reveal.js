'use strict';
const {getFirestore,FieldValue,FieldPath} = require('firebase-admin/firestore');
const {getStorage} = require('firebase-admin/storage');
const {onCall,HttpsError} = require('firebase-functions/v2/https');
const options = {region:'europe-west1',maxInstances:10,enforceAppCheck:process.env.FUNCTIONS_EMULATOR !== 'true'};
const db = () => getFirestore();
function caller(r) {if(!r.auth?.uid) throw new HttpsError('unauthenticated','Sign in required');return r.auth.uid;}
function input(data,keys) {
  if(!data || typeof data !== 'object' || Array.isArray(data) || Object.keys(data).some(k=>!keys.includes(k))) throw new HttpsError('invalid-argument','Invalid request');
}
function deny() {throw new HttpsError('permission-denied','Access denied');}
function validId(id) {return typeof id==='string' && id.length>0 && id.length<=260 && !id.includes('/') && id!=='.' && id!=='..';}
async function access(tx,id,user,requireRevealed=false) {
  if(!validId(id)) throw new HttpsError('invalid-argument','Invalid session');
  const ref=db().doc(`discoverySessions/${id}`),doc=await tx.get(ref),s=doc.data();
  if(!s || !validId(s.userAUid) || !validId(s.userBUid) || s.userAUid>=s.userBUid || id!==`${s.userAUid}_${s.userBUid}` || ![s.userAUid,s.userBUid].includes(user)) deny();
  const blocks=await tx.getAll(db().doc(`blocks/${s.userAUid}_${s.userBUid}`),db().doc(`blocks/${s.userBUid}_${s.userAUid}`));
  if(blocks.some(b=>b.exists) || !['hiddenChat','revealed'].includes(s.status) || (requireRevealed && s.status!=='revealed')) deny();
  // Legacy exposed requests need a trusted migration before use.
  if(s.status==='hiddenChat' && (s.userAWantsReveal!==false || s.userBWantsReveal!==false)) throw new HttpsError('failed-precondition','Session migration required');
  return {ref,s,other:s.userAUid===user ? s.userBUid : s.userAUid};
}
// Talk first: photos open only after both people have really talked.
const REQUIRED_MESSAGES=5;
async function messageCount(tx,id,user) {
  const sent=await tx.get(db().collection(`discoveryConversations/discovery_${id}/messages`).where('senderUid','==',user).limit(REQUIRED_MESSAGES).select());
  return sent.size;
}
async function revealState(r,write) {
  const user=caller(r); input(r.data,['sessionId']);
  return db().runTransaction(async tx=>{
    const {ref,s,other}=await access(tx,r.data.sessionId,user);
    const privateRef=ref.collection('serverPrivate').doc('reveal');
    const privateDoc=await tx.get(privateRef);
    const state=privateDoc.data() ?? {userAWantsReveal:false,userBWantsReveal:false};
    const ownKey=s.userAUid===user ? 'userAWantsReveal' : 'userBWantsReveal';
    const ownMessages=await messageCount(tx,r.data.sessionId,user),otherMessages=await messageCount(tx,r.data.sessionId,other);
    const progress={ownMessages,otherMessages,requiredMessages:REQUIRED_MESSAGES};
    if(s.status==='revealed') return {requested:true,revealed:true,...progress};
    if(write && state[ownKey]!==true) {
      if(ownMessages<REQUIRED_MESSAGES || otherMessages<REQUIRED_MESSAGES) throw new HttpsError('failed-precondition','Keep talking first');
      const next={...state,[ownKey]:true};
      tx.set(privateRef,next);
      if(next.userAWantsReveal===true && next.userBWantsReveal===true) {
        tx.update(ref,{status:'revealed',userAWantsReveal:true,userBWantsReveal:true,updatedAt:FieldValue.serverTimestamp()});
        return {requested:true,revealed:true,...progress};
      }
      // Do not touch public session timestamps/snapshots on a one-sided request.
      return {requested:true,revealed:false,...progress};
    }
    return {requested:state[ownKey]===true,revealed:false,...progress};
  });
}
exports.requestProfileReveal=onCall(options,r=>revealState(r,true));
exports.getProfileRevealState=onCall(options,r=>revealState(r,false));

// The stored age is a snapshot; birthdays pass. Derive it on UTC dates.
function currentAge(profile,fallback) {
  const born=profile?.birthDate?.toDate?.();
  if(!born) return fallback;
  const now=new Date();
  const before=now.getUTCMonth()<born.getUTCMonth() || (now.getUTCMonth()===born.getUTCMonth() && now.getUTCDate()<born.getUTCDate());
  return now.getUTCFullYear()-born.getUTCFullYear()-(before ? 1 : 0);
}
// The one line a member writes for strangers. Lines carrying a way to reach
// them outside NOX are dropped. Same patterns as member_sentence.dart.
const hasContact=text=>/@|https?:|www\.|\.(com|net|org|me|io|app|tr)\b|(\d[\s().-]*){7,}/i.test(text);
// Same list as member_avatar.dart and firestore.rules.
const avatars=['cloud','star','moon','sun','ghost','cat','owl','mushroom','cactus','robot','frog','flame'];
function publicCard(data) {
  const face=avatars.includes(data?.avatar) ? {avatar:data.avatar} : {};
  const text=typeof data?.sentence==='string' ? data.sentence.trim() : '';
  return text && text.length<=100 && !hasContact(text) ? {sentence:text,...face} : face;
}
// Existing profile fields only. No URL, private answer or birth date in the DTO.
const visible=['displayName','age','city','bio','personalityTraits','freeTimePreferences','datePreferences','conversationStyles','lifeGoals','musicPreferences','travelStyles','connectionValues'];
exports.getRevealedProfile=onCall(options,async r=>{
  const user=caller(r);input(r.data,['sessionId']);
  return db().runTransaction(async tx=>{
    const {other}=await access(tx,r.data.sessionId,user,true);
    const [own,open]=await tx.getAll(db().doc(`profiles/${other}`),db().doc(`publicProfiles/${other}`));
    const profile=own.data();
    if(!profile) throw new HttpsError('not-found','Profile unavailable');
    const shown={...profile,age:currentAge(profile,profile.age)};
    return {profile:{uid:other,...Object.fromEntries(visible.filter(k=>shown[k]!==undefined).map(k=>[k,shown[k]])),...publicCard(open.data()),photoCount:Array.isArray(profile.photoUrls) ? Math.min(profile.photoUrls.length,6) : 0}};
  });
});
function photoFile(url,owner) {
  let bucket,path;
  try {
    const u=new URL(url);
    if(u.protocol==='gs:') {bucket=u.hostname;path=decodeURIComponent(u.pathname.slice(1));}
    else if(u.protocol==='https:' && u.hostname==='firebasestorage.googleapis.com') {
      const m=u.pathname.match(/^\/v0\/b\/([^/]+)\/o\/(.+)$/);
      if(!m) deny(); bucket=m[1];path=decodeURIComponent(m[2]);
    } else deny();
  } catch(_) {deny();}
  const project=process.env.GCLOUD_PROJECT;
  if(![`${project}.appspot.com`,`${project}.firebasestorage.app`].includes(bucket) || !path.startsWith(`users/${owner}/`) || path.includes('/../')) deny();
  return getStorage().bucket(bucket).file(path);
}
exports.getRevealedPhoto=onCall(options,async r=>{
  const user=caller(r);input(r.data,['sessionId','index']);
  if(!Number.isInteger(r.data.index) || r.data.index<0 || r.data.index>=6) throw new HttpsError('invalid-argument','Invalid photo');
  const source=await db().runTransaction(async tx=>{
    const {other}=await access(tx,r.data.sessionId,user,true);
    const p=(await tx.get(db().doc(`profiles/${other}`))).data();
    const url=p?.photoUrls?.[r.data.index];
    if(typeof url!=='string') throw new HttpsError('not-found','Photo unavailable');
    return {url,other};
  });
  const file=photoFile(source.url,source.other),[meta]=await file.getMetadata();
  if(!['image/jpeg','image/png','image/webp'].includes(meta.contentType) || Number(meta.size)>2*1024*1024) throw new HttpsError('failed-precondition','Unsupported photo');
  const bytes=await new Promise((resolve,reject)=>{
    const chunks=[],stream=file.createReadStream();let size=0;
    stream.on('data',chunk=>{
      size+=chunk.length;
      if(size>2*1024*1024) stream.destroy(new HttpsError('failed-precondition','Unsupported photo'));
      else chunks.push(chunk);
    });
    stream.on('error',reject);
    stream.on('end',()=>resolve(Buffer.concat(chunks)));
  });
  // Recheck after Storage I/O, before releasing any bytes.
  await db().runTransaction(tx=>access(tx,r.data.sessionId,user,true));
  return {bytes:bytes.toString('base64')};
});

// Unset preferences mean "no filter". 80 is the open upper end of the range.
function wants(preferences,person) {
  const gender=preferences?.preferredGender,range=preferences?.preferredAgeRange;
  if(['woman','man'].includes(gender) && person.gender!==gender) return false;
  if(!Array.isArray(range) || range.length!==2 || !range.every(Number.isInteger) || !Number.isInteger(person.age)) return true;
  return person.age>=range[0] && (range[1]>=80 || person.age<=range[1]);
}

// Replace public document access with an anonymous allowlist gateway.
const anonymous=['uid','age','city','personalityTraits','freeTimePreferences','datePreferences','conversationStyles','lifeGoals','musicPreferences','travelStyles','connectionValues','discoveryEnabled'];
exports.getAnonymousProfiles=onCall(options,async r=>{
  const user=caller(r);input(r.data,['uids','limit','cursor']);
  const limit=r.data.limit ?? 10,cursor=r.data.cursor ?? null,ids=r.data.uids;
  if(!Number.isInteger(limit)||limit<1||limit>30 || (cursor!==null && !validId(cursor)) || (ids!==undefined && (!Array.isArray(ids)||ids.length>10||ids.some(id=>!validId(id))))) throw new HttpsError('invalid-argument','Invalid page');
  return db().runTransaction(async tx=>{
    const present=(doc,profile)=>{
      const p={...doc.data()},age=currentAge(profile,p.age);
      if(age!==undefined) p.age=age;
      return {...Object.fromEntries(anonymous.filter(k=>p[k]!==undefined).map(k=>[k,p[k]])),...publicCard(p),uid:doc.id};
    };
    const people=async docs=>{
      const paths=id=>[`profiles/${id}`,`preferences/${id}`,`blocks/${user}_${id}`,`blocks/${id}_${user}`,`interactions/${user}_${id}`];
      const rows=docs.length ? await tx.getAll(...docs.flatMap(d=>paths(d.id)).map(path=>db().doc(path))) : [];
      return docs.map((doc,i)=>{
        const [profile,preferences,ab,ba,own]=rows.slice(i*5,i*5+5);
        return {doc,profile:profile.data(),preferences:preferences.data(),blocked:ab.exists||ba.exists,answered:own.exists};
      });
    };
    if(ids!==undefined) {
      const docs=ids.length ? await tx.getAll(...ids.map(id=>db().doc(`publicProfiles/${id}`))) : [];
      const found=await people(docs.filter(d=>d.exists && d.id!==user));
      return {profiles:found.filter(f=>!f.blocked).map(f=>present(f.doc,f.profile)),nextCursor:null};
    }
    const [mine,myPreferences]=await tx.getAll(db().doc(`profiles/${user}`),db().doc(`preferences/${user}`));
    const me={gender:mine.data()?.gender,age:currentAge(mine.data(),mine.data()?.age)};
    const profiles=[];let last=cursor,more=true;
    // Filters can empty a page, so keep reading, but only a bounded amount.
    for(let page=0;page<5 && more && profiles.length<limit;page++) {
      let q=db().collection('publicProfiles').where('discoveryEnabled','==',true).orderBy(FieldPath.documentId()).limit(31);
      if(last!==null) q=q.startAfter(last);
      const docs=(await tx.get(q)).docs,batch=docs.slice(0,30);
      more=docs.length>30;
      for(const [index,f] of (await people(batch)).entries()) {
        last=f.doc.id;
        const person=present(f.doc,f.profile);
        // Adults-only discovery: legacy profiles without a verified-at-write age stay hidden.
        if(f.doc.id===user || f.blocked || f.answered || !(Number.isInteger(person.age) && person.age>=18) ||
           !wants(myPreferences.data(),{gender:f.profile?.gender,age:person.age}) || !wants(f.preferences,me)) continue;
        profiles.push(person);
        if(profiles.length===limit) {more=more || index<batch.length-1;break;}
      }
    }
    return {profiles,nextCursor:more ? last : null};
  });
});
