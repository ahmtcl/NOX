'use strict';
const {getFirestore, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {getStorage} = require('firebase-admin/storage');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall} = require('./standing');

// A voice gives away who is speaking, so it opens together with the photos:
// only in a chat whose session is `revealed`. The recording lies at
// voices/{session}/{message}.m4a, which no rule opens; the message itself
// carries `voice`, its length in seconds, in place of a text.
const MOST_BYTES = 1024 * 1024, MOST_SECONDS = 60;
// Keep in sync with `messageRates` in firestore.rules: one counter for both.
const LIMIT = 20, MINUTE = 60 * 1000;
const file = (session, message) => getStorage().bucket().file(`voices/${session}/${message}.m4a`);
const validSession = id => typeof id === 'string' && id.length <= 260 && id.includes('_') && !id.includes('/');
const validMessage = id => typeof id === 'string' && /^[\w-]{1,128}$/.test(id);
const refuse = (code, reason) => { throw new HttpsError(code, reason, {reason}); };

/** The boxes of an MP4 file between two offsets. */
function boxes(bytes, start, end) {
  const found = [];
  for (let at = start; at + 8 <= end;) {
    let size = bytes.readUInt32BE(at), head = 8;
    if (size === 1 && at + 16 <= end) { size = Number(bytes.readBigUInt64BE(at + 8)); head = 16; }
    if (size === 0) size = end - at;
    if (size < head || at + size > end) return null;
    found.push({type: bytes.toString('latin1', at + 4, at + 8), at, start: at + head, end: at + size});
    at += size;
  }
  return found;
}

/**
 * Whether this is one sound recording and nothing else, and how long it is.
 * Notes about the phone it was made with are blanked in place. Null if not.
 */
function inspect(bytes) {
  try {
    const top = boxes(bytes, 0, bytes.length), moov = top?.find(box => box.type === 'moov');
    if (top?.[0]?.type !== 'ftyp' || !moov) return null;
    const inner = (box, type) => (boxes(bytes, box.start, box.end) ?? []).filter(child => child.type === type);
    const tracks = inner(moov, 'trak').flatMap(track => inner(track, 'mdia')).flatMap(media => inner(media, 'hdlr'))
      .map(handler => bytes.toString('latin1', handler.start + 8, handler.start + 12));
    const [header] = inner(moov, 'mvhd');
    if (tracks.length !== 1 || inner(moov, 'trak').length !== 1 || tracks[0] !== 'soun' || !header) return null;
    const long = bytes[header.start] === 1;
    const scale = bytes.readUInt32BE(header.start + (long ? 20 : 12));
    const seconds = (long ? Number(bytes.readBigUInt64BE(header.start + 24)) : bytes.readUInt32BE(header.start + 16)) / scale;
    // A recorder stops a moment after it is told to.
    if (!(seconds > 0) || seconds > MOST_SECONDS + 2) return null;
    for (const box of [...top, ...boxes(bytes, moov.start, moov.end)]) {
      if (!['udta', 'meta', 'uuid'].includes(box.type)) continue;
      bytes.write('free', box.at + 4, 'latin1');
      bytes.fill(0, box.start, box.end);
    }
    return Math.min(MOST_SECONDS, Math.max(1, Math.round(seconds)));
  } catch (_) {
    return null;
  }
}

/** Removes every recording of one conversation. */
const eraseVoices = session => validSession(session) ? getStorage().bucket().deleteFiles({prefix: `voices/${session}/`}) : null;

async function readVoice(session, message) {
  const doc = await getFirestore().doc(`discoveryConversations/discovery_${session}/messages/${message}`).get();
  if (!Number.isInteger(doc.data()?.voice)) refuse('not-found', 'gone');
  try {
    return {audio: (await file(session, message).download())[0].toString('base64')};
  } catch (error) {
    if (error.code === 404) refuse('not-found', 'gone');
    throw error;
  }
}

module.exports = {
  eraseVoices, inspect, readVoice, validMessage, validSession,
  callables: ({options, uid, input}) => {
    const db = getFirestore();
    /** The caller is one of the two, nobody blocked, and the chat is open. */
    async function access(tx, id, user, stages) {
      if (!validSession(id)) throw new HttpsError('invalid-argument', 'Invalid session');
      const session = (await tx.get(db.doc(`discoverySessions/${id}`))).data();
      const {userAUid: a, userBUid: b} = session ?? {};
      if (!session || id !== `${a}_${b}` || ![a, b].includes(user)) refuse('permission-denied', 'accessDenied');
      const [ab, ba] = await tx.getAll(db.doc(`blocks/${a}_${b}`), db.doc(`blocks/${b}_${a}`));
      if (ab.exists || ba.exists || !['hiddenChat', 'revealed'].includes(session.status)) refuse('permission-denied', 'accessDenied');
      if (!stages.includes(session.status)) refuse('failed-precondition', 'notRevealed');
    }
    /** The next count for this member, or a refusal. */
    async function rate(tx, user, message) {
      const ref = db.doc(`messageRates/${user}`), old = (await tx.get(ref)).data();
      const fresh = !old?.since?.toMillis || Date.now() - old.since.toMillis() > MINUTE;
      if (!fresh && old.count >= LIMIT) refuse('resource-exhausted', 'tooFast');
      return () => tx.set(ref, {since: fresh ? FieldValue.serverTimestamp() : old.since, count: fresh ? 1 : old.count + 1, message});
    }

    return {
      sendVoice: memberCall(options, async request => {
        const user = uid(request), {sessionId: id, audio} = request.data ?? {};
        input(request.data, ['sessionId', 'audio']);
        if (typeof audio !== 'string' || !audio || audio.length > MOST_BYTES * 4 / 3 + 4 || !/^[A-Za-z0-9+/]+={0,2}$/.test(audio))
          throw new HttpsError('invalid-argument', 'Invalid recording');
        const bytes = Buffer.from(audio, 'base64'), seconds = inspect(bytes);
        if (seconds === null) throw new HttpsError('invalid-argument', 'Invalid recording');
        if (!validSession(id)) throw new HttpsError('invalid-argument', 'Invalid session');
        const chat = db.doc(`discoveryConversations/discovery_${id}`), message = chat.collection('messages').doc();
        const check = async tx => {
          await access(tx, id, user, ['revealed']);
          if (!(await tx.get(chat)).exists) refuse('permission-denied', 'accessDenied');
          return rate(tx, user, `${chat.id}/${message.id}`);
        };
        // Nothing is stored for someone who may not send it.
        await db.runTransaction(check, {readOnly: true});
        await file(id, message.id).save(bytes, {resumable: false, contentType: 'audio/mp4', metadata: {cacheControl: 'private, no-store'}});
        try {
          await db.runTransaction(async tx => {
            const count = await check(tx);
            count();
            tx.create(message, {id: message.id, conversationId: chat.id, senderUid: user, voice: seconds, createdAt: FieldValue.serverTimestamp()});
          });
        } catch (error) {
          await file(id, message.id).delete({ignoreNotFound: true});
          throw error;
        }
        return {id: message.id, seconds, at: Timestamp.now().toMillis()};
      }),
      getVoice: memberCall(options, async request => {
        const user = uid(request), {sessionId: id, messageId} = request.data ?? {};
        input(request.data, ['sessionId', 'messageId']);
        if (!validMessage(messageId)) throw new HttpsError('invalid-argument', 'Invalid message');
        await db.runTransaction(tx => access(tx, id, user, ['hiddenChat', 'revealed']), {readOnly: true});
        return readVoice(id, messageId);
      }),
    };
  },
};
