'use strict';
const {getStorage} = require('firebase-admin/storage');
const {HttpsError} = require('firebase-functions/v2/https');
function deny() {throw new HttpsError('permission-denied','Access denied');}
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
// The bytes of a member's own upload. Other owners and buckets are refused.
async function readPhoto(url,owner) {
  const file=photoFile(url,owner),[meta]=await file.getMetadata();
  if(!['image/jpeg','image/png','image/webp'].includes(meta.contentType) || Number(meta.size)>2*1024*1024) throw new HttpsError('failed-precondition','Unsupported photo');
  return new Promise((resolve,reject)=>{
    const chunks=[],stream=file.createReadStream();let size=0;
    stream.on('data',chunk=>{
      size+=chunk.length;
      if(size>2*1024*1024) stream.destroy(new HttpsError('failed-precondition','Unsupported photo'));
      else chunks.push(chunk);
    });
    stream.on('error',reject);
    stream.on('end',()=>resolve(Buffer.concat(chunks)));
  });
}
module.exports={photoFile,readPhoto};
