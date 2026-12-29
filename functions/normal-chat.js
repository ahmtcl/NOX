'use strict';
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall: onCall} = require('./standing');
const {adultCall} = require('./age');

// Use the existing authenticated/App Check callable configuration.
module.exports = ({options, uid, validUid, input, membership}) => {
  const db = getFirestore();
  class LegacyBlock extends Error {}
  function deny() { throw new HttpsError('permission-denied', 'Operation not permitted'); }
  async function run(handler) {
    try { return await db.runTransaction(handler); }
    catch (e) {
      if (e instanceof LegacyBlock) {
        // An observed legacy record invalidates the audit certification too.
        // Never leave rules trusting a certification known to be incorrect.
        await db.doc('serverSecurity/normalChat').set({canonicalBlocksReady: false}, {merge: true});
        deny();
      }
      throw e;
    }
  }
  function pair(request) {
    const caller = uid(request), data = request.data;
    input(data, ['userAUid', 'userBUid']);
    if (!validUid(data.userAUid) || !validUid(data.userBUid) || data.userAUid === data.userBUid)
      throw new HttpsError('invalid-argument', 'Invalid pair');
    const [a, b] = [data.userAUid, data.userBUid].sort();
    if (caller !== a && caller !== b) deny();
    return {a, b, id: `${a}_${b}`};
  }
  async function authorize(tx, p) {
    const [policy, ab, ba, interestAB, interestBA] = await tx.getAll(
      db.doc('serverSecurity/normalChat'), db.doc(`blocks/${p.a}_${p.b}`),
      db.doc(`blocks/${p.b}_${p.a}`), db.doc(`interactions/${p.a}_${p.b}`),
      db.doc(`interactions/${p.b}_${p.a}`));
    // Rules cannot query legacy randomly named blocks. Default-deny until an
    // administrator has audited/canonicalized them; never guess readiness.
    if (policy.data()?.canonicalBlocksReady !== true) deny();
    const interested = (doc, from, to) => doc.exists &&
      doc.data().fromUid === from && doc.data().toUid === to &&
      ['like', 'specialInterest'].includes(doc.data().type);
    // Without reciprocal interest, never distinguish reverse-block state.
    // This is a Match operation, not a free block-status oracle.
    if (!interested(interestAB, p.a, p.b) || !interested(interestBA, p.b, p.a)) return false;
    if (ab.exists || ba.exists) deny();
    // Also detect legacy records on each creation/reuse, even after readiness.
    const legacy = await Promise.all([p.a, p.b].map(from => tx.get(
      db.collection('blocks').where('blockerUid', '==', from)
        .where('blockedUid', '==', from === p.a ? p.b : p.a).limit(1))));
    if (legacy.some(q => !q.empty)) throw new LegacyBlock();
    return true;
  }
  function validMatch(doc, p) {
    const m = doc.data();
    return doc.exists && doc.id === p.id && m.userAUid === p.a &&
      m.userBUid === p.b && m.status === 'active';
  }
  function serialize(doc, p, conversation) {
    const d = doc.data();
    if (!d || d.userAUid !== p.a || d.userBUid !== p.b ||
        (conversation ? d.matchId !== p.id : d.status !== 'active')) deny();
    return {id: p.id, userAUid: p.a, userBUid: p.b,
      ...(conversation ? {matchId: p.id} : {status: 'active'}),
      createdAt: d.createdAt?.toMillis?.() ?? null,
      updatedAt: d.updatedAt?.toMillis?.() ?? null};
  }
  async function create(request, conversation) {
    const p = pair(request), matchRef = db.doc(`matches/${p.id}`);
    const target = conversation ? db.doc(`conversations/${p.id}`) : matchRef;
    const result = await run(async tx => {
      const mutual = await authorize(tx, p);
      const match = await tx.get(matchRef);
      const existing = conversation ? await tx.get(target) : match;
      if (!mutual) {
        if (conversation || match.exists) deny();
        return null;
      }
      if (conversation && !validMatch(match, p)) deny();
      // NOX is talk first: an open chat exists only after the mutual reveal.
      if (conversation && (await tx.get(db.doc(`discoverySessions/${p.id}`))).data()?.status !== 'revealed') deny();
      if (existing.exists) return serialize(existing, p, conversation);
      tx.create(target, {userAUid: p.a, userBUid: p.b,
        ...(conversation ? {matchId: p.id} : {status: 'active'}),
        createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
      return true;
    });
    if (result === null) return {match: null};
    // Recheck before returning an existing/new record (including concurrent block).
    return run(async tx => {
      if (!await authorize(tx, p)) deny();
      const match = await tx.get(matchRef);
      if (!validMatch(match, p)) deny();
      const doc = conversation ? await tx.get(target) : match;
      return {[conversation ? 'conversation' : 'match']: serialize(doc, p, conversation)};
    });
  }
  return {
    submitDiscoveryInteraction: adultCall(options, async request => {
      const caller = uid(request), data = request.data;
      input(data, ['fromUid', 'toUid', 'type', 'specialInterestReason']);
      const reasons = ['personality', 'humor', 'music', 'lifestyle', 'profileEnergy', 'overall'];
      if (!validUid(data.fromUid) || !validUid(data.toUid) ||
          data.fromUid === data.toUid || !['pass', 'like', 'specialInterest'].includes(data.type) ||
          (data.type === 'specialInterest' ? !reasons.includes(data.specialInterestReason)
            : Object.hasOwn(data, 'specialInterestReason')))
        throw new HttpsError('invalid-argument', 'Invalid interaction');
      if (caller !== data.fromUid) deny();
      const [a, b] = [data.fromUid, data.toUid].sort();
      const p = {a, b, id: `${a}_${b}`};
      const outgoing = db.doc(`interactions/${data.fromUid}_${data.toUid}`);
      const reverse = db.doc(`interactions/${data.toUid}_${data.fromUid}`);
      const matchRef = db.doc(`matches/${p.id}`);
      const created = await run(async tx => {
        const [policy, ab, ba, own, other, match, target, guess, ...plan] = await tx.getAll(
          db.doc('serverSecurity/normalChat'), db.doc(`blocks/${a}_${b}`),
          db.doc(`blocks/${b}_${a}`), outgoing, reverse, matchRef,
          db.doc(`publicProfiles/${data.toUid}`),
          db.doc(`photoGuesses/${caller}_${data.toUid}`), ...membership.refs(caller));
        if (policy.data()?.canonicalBlocksReady !== true || ab.exists || ba.exists) deny();
        const legacy = await Promise.all([a, b].map(from => tx.get(
          db.collection('blocks').where('blockerUid', '==', from)
            .where('blockedUid', '==', from === a ? b : a).limit(1))));
        if (legacy.some(q => !q.empty)) throw new LegacyBlock();
        if (own.exists && (own.data().fromUid !== caller || own.data().toUid !== data.toUid)) deny();
        if (match.exists && !validMatch(match, p)) deny();
        // Deleted accounts and made-up ids cannot receive interest.
        if (!target.exists) deny();
        // A retry of the same answer costs nothing.
        const repeated = own.exists && own.data().type === data.type;
        const spend = repeated ? () => {} : membership.spend(plan, data.type);
        const mutual = data.type !== 'pass' && other.exists &&
          other.data().fromUid === data.toUid && other.data().toUid === caller &&
          ['like', 'specialInterest'].includes(other.data().type);
        spend(tx);
        // The other person learns only of a right first guess, never of a miss.
        tx.set(outgoing, {...data,
          ...(data.type !== 'pass' && guess.data()?.first === true ? {guessedFirst: true} : {}),
          createdAt: own.data()?.createdAt ?? FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp()});
        if (mutual && !match.exists) {
          tx.create(matchRef, {userAUid: a, userBUid: b, status: 'active',
            createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
          return {guessedFirst: other.data().guessedFirst === true};
        }
        return null;
      });
      // Return only a newly created Match; retries must not repeat the UI feedback.
      if (!created) return {match: null};
      return run(async tx => {
        if (!await authorize(tx, p)) deny();
        const match = await tx.get(matchRef);
        if (!validMatch(match, p)) deny();
        return {match: serialize(match, p, false), ...(created.guessedFirst ? {guessedFirst: true} : {})};
      });
    }),
    createNormalMatch: onCall(options, request => create(request, false)),
    createNormalConversation: onCall(options, request => create(request, true)),
  };
};
