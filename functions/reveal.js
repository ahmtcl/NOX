'use strict';
const {getFirestore,FieldValue,FieldPath,Timestamp} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall: onCall,restricted} = require('./standing');
const {parse,passes} = require('./filters');
const {planOf} = require('./membership');
const {hasContact,showsPhoto,wants} = require('./people');
const {checkPhoto,checkRef} = require('./photo-check');
const {verifiedAmong} = require('./verification');
const {findable,mayLook,modeOf} = require('./visibility');
const {tripOf,elsewhere} = require('./trip');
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
  const blocks=await tx.getAll(db().doc(`blocks/${s.userAUid}_${s.userBUid}`),db().doc(`blocks/${s.userBUid}_${s.userAUid}`),db().doc(`standing/${s.userAUid===user ? s.userBUid : s.userAUid}`));
  if(blocks.slice(0,2).some(b=>b.exists) || restricted(blocks[2]) || !['hiddenChat','revealed'].includes(s.status) || (requireRevealed && s.status!=='revealed')) deny();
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
    const marked=await verifiedAmong((...refs)=>tx.getAll(...refs),[[other,profile]]);
    return {profile:{uid:other,...Object.fromEntries(visible.filter(k=>shown[k]!==undefined).map(k=>[k,shown[k]])),...publicCard(open.data(),other,profile.gender),...(marked.has(other) ? {verified:true} : {}),photoCount:Array.isArray(profile.photoUrls) ? Math.min(profile.photoUrls.length,6) : 0}};
  });
});
exports.getRevealedPhoto=onCall({...options,memory:'512MiB'},async r=>{
  const user=caller(r);input(r.data,['sessionId','index']);
  if(!Number.isInteger(r.data.index) || r.data.index<0 || r.data.index>=6) throw new HttpsError('invalid-argument','Invalid photo');
  const source=await db().runTransaction(async tx=>{
    const {other}=await access(tx,r.data.sessionId,user,true);
    const p=(await tx.get(db().doc(`profiles/${other}`))).data();
    const url=p?.photoUrls?.[r.data.index];
    if(typeof url!=='string') throw new HttpsError('not-found','Photo unavailable');
    return {url,other};
  });
  const {status,bytes}=await checkPhoto(source.url,source.other);
  // Recheck after Storage I/O, before releasing any bytes.
  const now=await db().runTransaction(async tx=>{
    await access(tx,r.data.sessionId,user,true);
    return (await tx.get(checkRef(source.url,source.other))).data()?.status;
  });
  // A photo waiting for its verdict is left out; the others still open.
  if(![status,now].every(value=>['ok','noFace'].includes(value))) return {bytes:null};
  return {bytes:bytes.toString('base64')};
});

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
      const name=typeof profile?.displayName==='string' ? profile.displayName.trim() : '',trip=tripOf(p);
      return {
        ...(trip ? {trip} : {}),
        ...Object.fromEntries(anonymous.filter(k=>p[k]!==undefined).map(k=>[k,p[k]])),
        ...(name && name.length<=40 && !hasContact(name) ? {displayName:name} : {}),
        ...(matched ? Object.fromEntries(matchedOnly.filter(k=>profile?.[k]!==undefined).map(k=>[k,profile[k]])) : {}),
        ...publicCard(p,doc.id,profile?.gender),uid:doc.id
      };
    };
    const people=async docs=>{
      const paths=id=>[`profiles/${id}`,`preferences/${id}`,`blocks/${user}_${id}`,`blocks/${id}_${user}`,`interactions/${user}_${id}`,`activity/${id}`,`standing/${id}`];
      const rows=docs.length ? await tx.getAll(...docs.flatMap(d=>paths(d.id)).map(path=>db().doc(path))) : [];
      return docs.map((doc,i)=>{
        // Someone kept out of NOX disappears like someone blocked.
        const [profile,preferences,ab,ba,own,activity,standing]=rows.slice(i*7,i*7+7);
        return {doc,profile:profile.data(),preferences:preferences.data(),blocked:ab.exists||ba.exists||restricted(standing),blockedByCaller:ab.exists,answered:own.exists,activeAt:activity.data()?.at};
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
      const marked=await verifiedAmong((...refs)=>tx.getAll(...refs),found.filter(f=>!f.blocked).map(f=>[f.doc.id,f.profile]));
      return {profiles:found.map((f,i)=>f.blocked ? null : {...present(f.doc,f.profile,matched(i)),...(matched(i) && modeOf(f.doc.data())==='away' ? {away:true} : {}),...(marked.has(f.doc.id) ? {verified:true} : {})}).filter(Boolean),nextCursor:null};
    }
    const [mine,myPreferences,membership,myCard]=await tx.getAll(db().doc(`profiles/${user}`),db().doc(`preferences/${user}`),db().doc(`memberships/${user}`),db().doc(`publicProfiles/${user}`));
    if(!mayLook(myCard.data(),membership)) return {profiles:[],nextCursor:null};
    const meets=docs=>findable((...refs)=>tx.getAll(...refs),user,docs);
    const me={gender:mine.data()?.gender},plan=planOf(membership);
    const from=elsewhere(plan==='deluxe' ? tripOf(myCard.data()) : null,mine.data(),parse(r.data.filter,plan));
    const photos=new Map(),chosen=new Map();
    const suits=f=>{
      const person=present(f.doc,f.profile);
      // Adults-only discovery: legacy profiles without a verified-at-write age stay hidden.
      return f.doc.id!==user && !f.blocked && !f.answered && Number.isInteger(person.age) && person.age>=18 &&
        wants(myPreferences.data(),{gender:f.profile?.gender}) && wants(f.preferences,me) &&
        passes(from.filter,from.mine,{person,profile:f.profile,activeAt:f.activeAt}) ? (chosen.set(f.doc.id,f.profile),showsPhoto(f.preferences,f.profile) && photos.set(f.doc.id,f.profile.photoUrls[0]),person) : null;
    };
    const profiles=[],boosted=[];let last=cursor,more=true;
    if(cursor===null) {
      // Boosted people come first, on top of the page, and only if they suit.
      const ids=(await tx.get(db().collection('boosts').where('until','>',Timestamp.now()).orderBy('until').limit(30))).docs.map(d=>d.id);
      const cards=ids.length ? await tx.getAll(...ids.map(id=>db().doc(`publicProfiles/${id}`))) : [];
      const open=await meets(cards);
      for(const f of await people(cards.filter(d=>open.has(d.id)))) {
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
      const open=await meets(batch);
      for(const [index,f] of (await people(batch)).entries()) {
        last=f.doc.id;
        const person=first.has(f.doc.id) || !open.has(f.doc.id) ? null : suits(f);
        if(!person) continue;
        profiles.push(person);
        if(profiles.length===limit) {more=more || index<batch.length-1;break;}
      }
    }
    // Only approved photos are offered; everyone else keeps their character.
    const refs=[...boosted,...profiles].flatMap(p=>{
      try {return photos.has(p.uid) ? [[p,checkRef(photos.get(p.uid),p.uid)]] : [];} catch(_) {return [];}
    });
    const checks=refs.length ? await tx.getAll(...refs.map(([,ref])=>ref)) : [];
    refs.forEach(([p],i)=>{if(checks[i].data()?.status==='ok') p.photo=true;});
    const marked=await verifiedAmong((...refs)=>tx.getAll(...refs),[...boosted,...profiles].map(p=>[p.uid,chosen.get(p.uid)]));
    for(const p of [...boosted,...profiles]) if(marked.has(p.uid)) p.verified=true;
    return {profiles:[...boosted,...profiles],nextCursor:more ? last : null};
  });
});
