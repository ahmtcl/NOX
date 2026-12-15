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

// Existing profile fields only. No URL, private answer or birth date in the DTO.
const visible=['displayName','age','city','bio','personalityTraits','freeTimePreferences','datePreferences','conversationStyles','lifeGoals','musicPreferences','travelStyles','connectionValues'];
exports.getRevealedProfile=onCall(options,async r=>{
  const user=caller(r);input(r.data,['sessionId']);
  return db().runTransaction(async tx=>{
    const {other}=await access(tx,r.data.sessionId,user,true);
    const profile=(await tx.get(db().doc(`profiles/${other}`))).data();
    if(!profile) throw new HttpsError('not-found','Profile unavailable');
    return {profile:{uid:other,...Object.fromEntries(visible.filter(k=>profile[k]!==undefined).map(k=>[k,profile[k]])),photoCount:Array.isArray(profile.photoUrls) ? Math.min(profile.photoUrls.length,6) : 0}};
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

// Replace public document access with an anonymous allowlist gateway.
const anonymous=['uid','age','city','personalityTraits','freeTimePreferences','datePreferences','conversationStyles','lifeGoals','musicPreferences','travelStyles','connectionValues','discoveryEnabled'];
exports.getAnonymousProfiles=onCall(options,async r=>{
  const user=caller(r);input(r.data,['uids','limit','cursor']);
  const limit=r.data.limit ?? 10,cursor=r.data.cursor ?? null,ids=r.data.uids;
  if(!Number.isInteger(limit)||limit<1||limit>30 || (cursor!==null && !validId(cursor)) || (ids!==undefined && (!Array.isArray(ids)||ids.length>10||ids.some(id=>!validId(id))))) throw new HttpsError('invalid-argument','Invalid page');
  return db().runTransaction(async tx=>{
    let docs;
    if(ids!==undefined) docs=ids.length ? await tx.getAll(...ids.map(id=>db().doc(`publicProfiles/${id}`))) : [];
    else {
      let q=db().collection('publicProfiles').where('discoveryEnabled','==',true).orderBy(FieldPath.documentId()).limit(limit+1);
      if(cursor!==null) q=q.startAfter(cursor);
      docs=(await tx.get(q)).docs;
    }
    const profiles=[];
    for(const doc of docs.slice(0,ids ? 10 : limit)) {
      if(!doc.exists || doc.id===user) continue;
      const blocks=await tx.getAll(db().doc(`blocks/${user}_${doc.id}`),db().doc(`blocks/${doc.id}_${user}`));
      if(blocks.some(b=>b.exists)) continue;
      const p=doc.data();
      // Adults-only discovery: legacy profiles without a verified-at-write age stay hidden.
      if(ids===undefined && !(Number.isInteger(p.age) && p.age>=18)) continue;
      profiles.push({...Object.fromEntries(anonymous.filter(k=>p[k]!==undefined).map(k=>[k,p[k]])),uid:doc.id});
    }
    return {profiles,nextCursor:ids===undefined && docs.length>limit ? docs[limit-1].id : null};
  });
});
