// Run only against a demo Firestore emulator; no production credentials.
const assert = require('node:assert/strict');
const host = process.env.FIRESTORE_EMULATOR_HOST;
if (!host) throw Error('FIRESTORE_EMULATOR_HOST required');
const project = 'demo-nox';
const root = `http://${host}/v1/projects/${project}/databases/(default)/documents`;
const token = uid => {
  const enc = value => Buffer.from(JSON.stringify(value)).toString('base64url');
  return `${enc({alg:'none',typ:'JWT'})}.${enc({sub:uid,user_id:uid,aud:project,iss:`https://securetoken.google.com/${project}`,iat:Math.floor(Date.now()/1000),exp:Math.floor(Date.now()/1000)+3600,firebase:{sign_in_provider:'custom',identities:{}}})}.`;
};
const value = v => Array.isArray(v) ? {arrayValue:{values:v.map(value)}} : typeof v === 'boolean' ? {booleanValue:v} : typeof v === 'string' ? {stringValue:v} : {integerValue:String(v)};
const fields = data => Object.fromEntries(Object.entries(data).map(([k,v]) => [k,value(v)]));
async function request(path,uid,method='GET',data) {
  return fetch(`${root}/${path}`,{method,headers:{Authorization:`Bearer ${uid === 'owner' ? 'owner' : token(uid)}`,'Content-Type':'application/json'},body:data ? JSON.stringify({fields:fields(data)}) : undefined});
}
async function check(path,uid,allowed) { const r = await request(path,uid); assert.equal(r.status,allowed ? 200 : 403,`${uid} ${path}: ${await r.text()}`); }
async function write(path,uid,data,timestamps=['createdAt','updatedAt']) {
  const r = await fetch(`${root}:commit`,{method:'POST',headers:{Authorization:`Bearer ${uid === 'owner' ? 'owner' : token(uid)}`,'Content-Type':'application/json'},body:JSON.stringify({writes:[...(path.includes('/messages/')&&uid!=='owner'?[{update:{name:`projects/${project}/databases/(default)/documents/messageRates/${uid}`,fields:fields({count:1,message:`${path.split('/')[1]}/${path.split('/')[3]}`})},updateTransforms:[{fieldPath:'since',setToServerValue:'REQUEST_TIME'}]}]:[]),{update:{name:`projects/${project}/databases/(default)/documents/${path}`,fields:fields(data)},updateTransforms:timestamps.map(fieldPath=>({fieldPath,setToServerValue:'REQUEST_TIME'}))}]})});
  return r;
}
(async()=>{
  // Private list queries are owner-only, including empty query results.
  const query = uid => fetch(`${root}:runQuery`,{method:'POST',headers:{Authorization:`Bearer ${token(uid)}`,'Content-Type':'application/json'},body:JSON.stringify({structuredQuery:{from:[{collectionId:'blocks'}],where:{fieldFilter:{field:{fieldPath:'blockerUid'},op:'EQUAL',value:{stringValue:'a'}}}}})});
  assert.equal((await query('a')).status,200);
  assert.equal((await query('b')).status,403);
  const fresh={userAUid:'a',userBUid:'b',status:'questions',questionIds:['q','r','s'],currentQuestionIndex:0,userAWantsReveal:false,userBWantsReveal:false};
  // Match/normal conversation creation is now callable-only, even for participants.
  for (const [from,to] of [['a','b'],['b','a']]) {
    assert.equal((await request(`interactions/${from}_${to}`,'owner','PATCH',{fromUid:from,toUid:to,type:'like'})).status,200);
  }
  const mutualMatch={userAUid:'a',userBUid:'b',status:'active'};
  assert.equal((await write('matches/a_b','x',mutualMatch)).status,403);
  assert.equal((await write('matches/forged','a',mutualMatch)).status,403);
  assert.equal((await write('matches/a_b','a',mutualMatch)).status,403);
  assert.equal((await write('conversations/a_b','b',{userAUid:'a',userBUid:'b',matchId:'a_b'})).status,403);
  let r=await write('discoverySessions/a_b','a',fresh); assert.equal(r.status,403,await r.text());
  r=await write('discoverySessions/a_b','owner',fresh); assert.equal(r.status,200,await r.text());
  assert.equal((await write('discoverySessions/a_b','a',{...fresh,status:'revealed',currentQuestionIndex:2})).status,403);
  assert.equal((await write('discoverySessions/a_b','a',{...fresh,currentQuestionIndex:1})).status,403);
  assert.equal((await write('discoverySessions/a_b','a',{...fresh,userBWantsReveal:true})).status,403);
  assert.equal((await request('discoverySessions/a_b/answers/q_a','a')).status,404);
  await check('discoverySessions/a_b/answers/q_b','a',false);
  assert.equal((await request('discoverySessions/a_b','owner','DELETE')).status,200);
  // Missing sessions cannot be probed; only the authenticated callable creates.
  await check('discoverySessions/a_b','a',false);
  r=await write('discoverySessions/a_b','owner',fresh); assert.equal(r.status,200,await r.text());
  r=await write('discoverySessions/a_b/answers/q_a','a',{sessionId:'a_b',questionId:'q',userUid:'a',text:'answer'},['createdAt']); assert.equal(r.status,200,await r.text());
  r=await write('discoverySessions/a_b/answers/q_b','b',{sessionId:'a_b',questionId:'q',userUid:'b',text:'answer'},['createdAt']); assert.equal(r.status,200,await r.text());
  const s={...fresh,status:'hiddenChat',currentQuestionIndex:2};
  const c={sessionId:'a_b',userAUid:'a',userBUid:'b'};
  for(const [path,data] of [['discoverySessions/a_b',s],['discoveryConversations/discovery_a_b',c],['discoveryConversations/discovery_a_b/messages/m',{senderUid:'a',text:'hello'}],['discoverySessions/a_b/answers/q_a',{userUid:'a',questionId:'q',text:'answer'}]]) assert.equal((await request(path,'owner','PATCH',data)).status,200);
  assert.equal((await request('discoveryConversations/discovery_a_b','owner','DELETE')).status,200);
  assert.equal((await request('discoveryConversations/discovery_a_b','a')).status,404);
  await check('discoveryConversations/discovery_a_b','x',false);
  r=await write('discoveryConversations/discovery_a_b','a',c); assert.equal(r.status,200,await r.text());
  r=await write('discoveryConversations/discovery_a_b/messages/allowed','b',{id:'allowed',conversationId:'discovery_a_b',senderUid:'b',text:'allowed'},['createdAt']); assert.equal(r.status,200,await r.text());
  const paths=['discoverySessions/a_b','discoveryConversations/discovery_a_b','discoveryConversations/discovery_a_b/messages/m','discoverySessions/a_b/answers/q_a'];
  for(const path of paths) { await check(path,'a',true); await check(path,'x',false); }
  const sessionsQuery = uid => fetch(`${root}:runQuery`,{method:'POST',headers:{Authorization:`Bearer ${token(uid)}`,'Content-Type':'application/json'},body:JSON.stringify({structuredQuery:{from:[{collectionId:'discoverySessions'}],where:{fieldFilter:{field:{fieldPath:'userAUid'},op:'EQUAL',value:{stringValue:'a'}}}}})});
  // Participant-only listing cannot prove reverse-block paths. Preserve deny.
  r=await sessionsQuery('a'); assert.equal(r.status,403,await r.text());
  assert.equal((await sessionsQuery('x')).status,403);
  for(const [blocker,blocked] of [['a','b'],['b','a']]) {
    const path=`blocks/${blocker}_${blocked}`;
    assert.equal((await request(path,'owner','PATCH',{blockerUid:blocker,blockedUid:blocked})).status,200);
    await check(path,blocker,true); await check(path,blocked,false); await check(path,'x',false);
    for(const p of paths) { await check(p,'a',false); await check(p,'b',false); }
    for(const uid of ['a','b','x']) {
      assert.equal((await write('discoverySessions/a_b',uid,fresh)).status,403);
      assert.equal((await write('discoveryConversations/discovery_a_b',uid,c)).status,403);
      assert.equal((await write(`discoveryConversations/discovery_a_b/messages/${uid}`,uid,{id:uid,conversationId:'discovery_a_b',senderUid:uid,text:'blocked'},['createdAt'])).status,403);
    }
    assert.equal((await request(path,'owner','DELETE')).status,200);
  }
  assert.equal((await request('discoverySessions/a_b','owner','PATCH',{...s,status:'closed'})).status,200);
  await check('discoveryConversations/discovery_a_b','a',false);
  await check('discoveryConversations/discovery_a_b/messages/m','a',false);
  assert.equal((await write('blocks/arbitrary-id','a',{blockerUid:'a',blockedUid:'b'},['createdAt'])).status,403);
  assert.equal((await write('blocks/a_b','a',{blockerUid:'a',blockedUid:'b'},['createdAt'])).status,200);
  console.log('Discovery block rules: participant, third-party, private blocks and both directions passed');
})().catch(e=>{console.error(e);process.exitCode=1;});
