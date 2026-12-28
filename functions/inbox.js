'use strict';
const {getFirestore, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {onDocumentCreated, onDocumentWritten} = require('firebase-functions/v2/firestore');
const {notify} = require('./push');

// `inbox/{uid}/chats/{sessionId}` tells one member where a conversation stands:
//   status, index   the stage, as in the session
//   turn            whether the next step is theirs
//   opened          both answers to the current question can be read
//   text, mine      the beginning of the last message, and who wrote it
//   voice           its length in seconds, when it was spoken and has no text
//   unread          what happened since they last looked; they may set it to 0
//   at              when something last happened
//   pushedAt        when their phone was last told about it
// It is worked out from the conversation itself, so a trigger that runs twice or
// late does no harm. A private wish to reveal is never mentioned here.
const STAGES = ['questions', 'hiddenChat', 'revealed'], QUIET = 10 * 60 * 1000, PREVIEW = 140, MOST = 99;
const usable = value => typeof value === 'string' && value !== '' && !value.includes('/');

/** `by` caused `event` and has seen it; without an event nothing is new. */
async function refresh(id, {event = null, by = null, at = null, kind = null} = {}) {
  const db = getFirestore();
  const told = await db.runTransaction(async tx => {
    const tell = [];
    const sessionRef = db.doc(`discoverySessions/${id}`), session = (await tx.get(sessionRef)).data();
    const users = session ? [session.userAUid, session.userBUid] : id.split('_');
    if (users.length !== 2 || !users.every(usable) || users.join('_') !== id) return tell;
    const refs = users.map(user => db.doc(`inbox/${user}/chats/${id}`));
    const [ab, ba, ...entries] = await tx.getAll(db.doc(`blocks/${id}`), db.doc(`blocks/${users[1]}_${users[0]}`), ...refs);
    if (!STAGES.includes(session?.status) || ab.exists || ba.exists) {
      for (const ref of refs) tx.delete(ref);
      return tell;
    }
    const index = Number.isInteger(session.currentQuestionIndex) ? session.currentQuestionIndex : 0;
    let turns = [true, true], opened = false, last = null;
    if (session.status === 'questions') {
      const question = session.questionIds?.[index];
      const [a, b] = (await tx.getAll(...users.map(user => sessionRef.collection('answers').doc(`${question}_${user}`)))).map(doc => doc.exists);
      opened = a && b;
      turns = [!a || opened, !b || opened];
    } else {
      const newest = await tx.get(db.collection(`discoveryConversations/discovery_${id}/messages`).orderBy('createdAt', 'desc').limit(1));
      last = newest.docs[0]?.data() ?? null;
      if (last) turns = users.map(user => user !== last.senderUid);
    }
    users.forEach((user, i) => {
      const old = entries[i].data(), known = old?.events ?? [], again = known.includes(event);
      const unread = event === null || again ? old?.unread ?? 0 : user === by ? 0 : Math.min(MOST, (old?.unread ?? 0) + 1);
      // A run of messages rings once, until they look or some time has passed.
      const push = event !== null && !again && user !== by && (kind === 'reveals' || !old?.unread || Date.now() - (old.pushedAt?.toMillis() ?? 0) > QUIET);
      if (push) tell.push(user);
      const when = [old?.at, last?.createdAt, at, ...(old ? [] : [session.updatedAt])].filter(value => value?.toMillis)
        .sort((x, y) => y.toMillis() - x.toMillis())[0] ?? Timestamp.now();
      tx.set(refs[i], {status: session.status, index, turn: turns[i], opened,
        text: typeof last?.text === 'string' ? [...last.text].slice(0, PREVIEW).join('') : null, mine: last?.senderUid === user,
        ...(Number.isInteger(last?.voice) ? {voice: last.voice} : {}),
        unread, at: when, events: event === null || again ? known : [...known, event].slice(-10),
        pushedAt: push ? Timestamp.now() : old?.pushedAt ?? null, updatedAt: FieldValue.serverTimestamp()});
    });
    return tell;
  });
  if (kind) await Promise.all(told.map(user => notify(user, kind)));
}

module.exports = ({options}) => {
  const on = document => ({document, region: options.region, maxInstances: options.maxInstances, retry: true});
  const when = event => Timestamp.fromDate(new Date(event.time));
  return {
    inboxSession: onDocumentWritten(on('discoverySessions/{id}'), async event => {
      const before = event.data.before.data(), after = event.data.after.data();
      if (before && after && before.status === after.status && before.currentQuestionIndex === after.currentQuestionIndex) return;
      // A session that went away is not news for one that took its place.
      await refresh(event.params.id, after ? {event: event.id, at: when(event), kind: after.status === 'revealed' ? 'reveals' : 'turns'} : {});
    }),
    inboxAnswer: onDocumentCreated(on('discoverySessions/{id}/answers/{answer}'), event =>
      refresh(event.params.id, {event: event.id, by: event.data?.data()?.userUid, at: when(event), kind: 'turns'})),
    inboxMessage: onDocumentCreated(on('discoveryConversations/{id}/messages/{message}'), async event => {
      if (!event.params.id.startsWith('discovery_')) return;
      await refresh(event.params.id.slice('discovery_'.length), {event: event.id, by: event.data?.data()?.senderUid, kind: 'messages'});
    }),
    // A blocked conversation disappears for both and comes back with the unblock.
    inboxBlock: onDocumentWritten(on('blocks/{id}'), async event => {
      const {blockerUid, blockedUid} = (event.data.after.data() ?? event.data.before.data()) ?? {};
      if (usable(blockerUid) && usable(blockedUid)) await refresh([blockerUid, blockedUid].sort().join('_'));
    }),
  };
};
