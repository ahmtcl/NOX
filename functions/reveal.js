'use strict';
const {getFirestore,FieldValue,FieldPath,Timestamp} = require('firebase-admin/firestore');
const {getStorage} = require('firebase-admin/storage');
const {onCall,HttpsError} = require('firebase-functions/v2/https');
const {parse,passes} = require('./filters');
const {planOf} = require('./membership');
const BOOSTED = 5;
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
// Photos open only when both people have agreed; nothing else opens them.
async function revealState(r,write) {
  const user=caller(r); input(r.data,['sessionId']);
  return db().runTransaction(async tx=>{
    const {ref,s}=await access(tx,r.data.sessionId,user);
    const privateRef=ref.collection('serverPrivate').doc('reveal');
    const privateDoc=await tx.get(privateRef);
    const state=privateDoc.data() ?? {userAWantsReveal:false,userBWantsReveal:false};
    const ownKey=s.userAUid===user ? 'userAWantsReveal' : 'userBWantsReveal';
    if(s.status==='revealed') return {requested:true,revealed:true};
    if(write && state[ownKey]!==true) {
      const next={...state,[ownKey]:true};
      tx.set(privateRef,next);
      if(next.userAWantsReveal===true && next.userBWantsReveal===true) {
        tx.update(ref,{status:'revealed',userAWantsReveal:true,userBWantsReveal:true,updatedAt:FieldValue.serverTimestamp()});
        return {requested:true,revealed:true};
      }
      // Do not touch public session timestamps/snapshots on a one-sided request.
      return {requested:true,revealed:false};
    }
    return {requested:state[ownKey]===true,revealed:false};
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
// Same lists and default as member_avatar.dart; firestore.rules has the ids too.
const womanAvatars=['womanBun','womanLong','womanBob','womanCurls','womanPonytail','womanFringe','womanWaves','womanScarf'];
const manAvatars=['manQuiff','manBeard','manShort','manCurls','manGlasses','manCap','manLong','manMoustache'];
// Women always stand behind a woman's figure and men behind a man's.
function avatarFor(uid,chosen,gender) {
  const fitting=gender==='woman' ? womanAvatars : gender==='man' ? manAvatars : [...womanAvatars,...manAvatars];
  if(fitting.includes(chosen)) return chosen;
  let hash=0x811c9dc5;
  for(let i=0;i<uid.length;i++) hash=Math.imul(hash^uid.charCodeAt(i),0x01000193)>>>0;
  return fitting[hash%fitting.length];
}
function publicCard(data,uid,gender) {
  const face={avatar:avatarFor(uid,data?.avatar,gender)};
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
    return {profile:{uid:other,...Object.fromEntries(visible.filter(k=>shown[k]!==undefined).map(k=>[k,shown[k]])),...publicCard(open.data(),other,profile.gender),photoCount:Array.isArray(profile.photoUrls) ? Math.min(profile.photoUrls.length,6) : 0}};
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

// Who someone wants to meet counts both ways. Age is a filter, not a preference.
function wants(preferences,person) {
  const gender=preferences?.preferredGender;
  return !['woman','man'].includes(gender) || person.gender===gender;
}

// Replace public document access with an anonymous allowlist gateway.
const anonymous=['uid','age','city','personalityTraits','freeTimePreferences','datePreferences','conversationStyles','lifeGoals','musicPreferences','travelStyles','connectionValues','discoveryEnabled'];
// People in an active match read the rest of the profile; photos stay behind
// the mutual reveal.
const matchedOnly=['bio','attractionPreferences','weekendStyles'];
exports.getAnonymousProfiles=onCall(options,async r=>{
  const user=caller(r);input(r.data,['uids','limit','cursor','blocked','filter']);
  const limit=r.data.limit ?? 10,cursor=r.data.cursor ?? null,ids=r.data.uids;
  if(!Number.isInteger(limit)||limit<1||limit>30 || (cursor!==null && !validId(cursor)) || (ids!==undefined && (!Array.isArray(ids)||ids.length>10||ids.some(id=>!validId(id))))) throw new HttpsError('invalid-argument','Invalid page');
  return db().runTransaction(async tx=>{
    const present=(doc,profile,matched=false)=>{
      const p={...doc.data()},age=currentAge(profile,p.age);
      if(age!==undefined) p.age=age;
      const name=typeof profile?.displayName==='string' ? profile.displayName.trim() : '';
      return {
        ...Object.fromEntries(anonymous.filter(k=>p[k]!==undefined).map(k=>[k,p[k]])),
        ...(name && name.length<=40 && !hasContact(name) ? {displayName:name} : {}),
        ...(matched ? Object.fromEntries(matchedOnly.filter(k=>profile?.[k]!==undefined).map(k=>[k,profile[k]])) : {}),
        ...publicCard(p,doc.id,profile?.gender),uid:doc.id
      };
    };
    const people=async docs=>{
      const paths=id=>[`profiles/${id}`,`preferences/${id}`,`blocks/${user}_${id}`,`blocks/${id}_${user}`,`interactions/${user}_${id}`,`activity/${id}`];
      const rows=docs.length ? await tx.getAll(...docs.flatMap(d=>paths(d.id)).map(path=>db().doc(path))) : [];
      return docs.map((doc,i)=>{
        const [profile,preferences,ab,ba,own,activity]=rows.slice(i*6,i*6+6);
        return {doc,profile:profile.data(),preferences:preferences.data(),blocked:ab.exists||ba.exists,blockedByCaller:ab.exists,answered:own.exists,activeAt:activity.data()?.at};
      });
    };
    if(ids!==undefined) {
      const docs=ids.length ? await tx.getAll(...ids.map(id=>db().doc(`publicProfiles/${id}`))) : [];
      const found=await people(docs.filter(d=>d.exists && d.id!==user));
      // For the caller's own block list: who it was, and nothing more.
      if(r.data.blocked===true) return {profiles:found.filter(f=>f.blockedByCaller).map(f=>{
        const {uid,displayName,avatar}=present(f.doc,f.profile);
        return {uid,avatar,...(displayName ? {displayName} : {})};
      }),nextCursor:null};
      const pair=id=>[user,id].sort();
      const proof=found.length ? await tx.getAll(...found.flatMap(({doc:{id}})=>[`matches/${pair(id).join('_')}`,`interactions/${user}_${id}`,`interactions/${id}_${user}`]).map(path=>db().doc(path))) : [];
      // A match document alone is not proof: both people must have said yes.
      const matched=i=>{
        const [match,mine,theirs]=proof.slice(i*3,i*3+3),[a,b]=pair(found[i].doc.id),m=match.data();
        const yes=doc=>['like','specialInterest'].includes(doc.data()?.type);
        return m?.status==='active' && m.userAUid===a && m.userBUid===b && yes(mine) && yes(theirs);
      };
      return {profiles:found.map((f,i)=>f.blocked ? null : present(f.doc,f.profile,matched(i))).filter(Boolean),nextCursor:null};
    }
    const [mine,myPreferences,membership]=await tx.getAll(db().doc(`profiles/${user}`),db().doc(`preferences/${user}`),db().doc(`memberships/${user}`));
    const me={gender:mine.data()?.gender},filter=parse(r.data.filter,planOf(membership));
    const suits=f=>{
      const person=present(f.doc,f.profile);
      // Adults-only discovery: legacy profiles without a verified-at-write age stay hidden.
      return f.doc.id!==user && !f.blocked && !f.answered && Number.isInteger(person.age) && person.age>=18 &&
        wants(myPreferences.data(),{gender:f.profile?.gender}) && wants(f.preferences,me) &&
        passes(filter,mine.data(),{person,profile:f.profile,activeAt:f.activeAt}) ? person : null;
    };
    const profiles=[],boosted=[];let last=cursor,more=true;
    if(cursor===null) {
      // Boosted people come first, on top of the page, and only if they suit.
      const ids=(await tx.get(db().collection('boosts').where('until','>',Timestamp.now()).orderBy('until').limit(30))).docs.map(d=>d.id);
      const cards=ids.length ? await tx.getAll(...ids.map(id=>db().doc(`publicProfiles/${id}`))) : [];
      for(const f of await people(cards.filter(d=>d.data()?.discoveryEnabled===true))) {
        const person=suits(f);
        if(person && boosted.length<BOOSTED) boosted.push({...person,boosted:true});
      }
    }
    const first=new Set(boosted.map(p=>p.uid));
    // Filters can empty a page, so keep reading, but only a bounded amount.
    for(let page=0;page<5 && more && profiles.length<limit;page++) {
      let q=db().collection('publicProfiles').where('discoveryEnabled','==',true).orderBy(FieldPath.documentId()).limit(31);
      if(last!==null) q=q.startAfter(last);
      const docs=(await tx.get(q)).docs,batch=docs.slice(0,30);
      more=docs.length>30;
      for(const [index,f] of (await people(batch)).entries()) {
        last=f.doc.id;
        const person=first.has(f.doc.id) ? null : suits(f);
        if(!person) continue;
        profiles.push(person);
        if(profiles.length===limit) {more=more || index<batch.length-1;break;}
      }
    }
    return {profiles:[...boosted,...profiles],nextCursor:more ? last : null};
  });
});
