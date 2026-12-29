'use strict';
const {getFirestore, FieldPath, Timestamp} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {memberCall: onCall, restricted} = require('./standing');
const {adultCall} = require('./age');
const {planOf} = require('./membership');

const LIKES = ['like', 'specialInterest'];
// The summary is exact for the newest hundred; older ones are only counted.
const NEWEST = 100;

// Who is interested in the caller. Clients cannot read these documents
// themselves: how many is for everyone, who it is comes with Deluxe.
module.exports = ({options, uid, validUid, input}) => {
  const db = getFirestore();
  const incoming = (user, types = LIKES) => db.collection('interactions').where('toUid', '==', user).where('type', 'in', types);
  const newest = user => incoming(user).orderBy('createdAt', 'desc').orderBy(FieldPath.documentId(), 'desc');

  // Those who still wait for an answer, without anyone blocked either way.
  async function waiting(user, docs) {
    const own = docs.filter(d => validUid(d.data().fromUid) && d.data().fromUid !== user);
    if (!own.length) return [];
    const rows = await db.getAll(...own.flatMap(d => {
      const from = d.data().fromUid;
      return [`interactions/${user}_${from}`, `blocks/${user}_${from}`, `blocks/${from}_${user}`, `standing/${from}`].map(path => db.doc(path));
    }));
    return own.filter((_, i) => !rows.slice(i * 4, i * 4 + 3).some(row => row.exists) && !restricted(rows[i * 4 + 3]));
  }

  // A cursor is a place in the order, so it outlives the row it came from.
  const mark = doc => {
    const at = doc.data().createdAt;
    return `${at.seconds}.${at.nanoseconds}.${doc.id}`;
  };
  function place(cursor) {
    const parts = typeof cursor === 'string' && cursor.length <= 300 ? /^(\d{1,11})\.(\d{1,9})\.([^/]+)$/.exec(cursor) : null;
    if (!parts) throw new HttpsError('invalid-argument', 'Invalid page');
    return [new Timestamp(Number(parts[1]), Number(parts[2])), parts[3]];
  }

  return {
    getIncomingSummary: onCall(options, async request => {
      const user = uid(request);
      input(request.data ?? {}, []);
      const docs = (await newest(user).limit(NEWEST).get()).docs;
      const open = await waiting(user, docs);
      const count = async type => {
        const of = list => list.filter(d => d.data().type === type).length;
        if (docs.length < NEWEST) return of(open);
        const all = (await incoming(user, [type]).count().get()).data().count;
        return of(open) + Math.max(0, all - of(docs));
      };
      const [likes, specialInterests] = await Promise.all(LIKES.map(count));
      return {likes, specialInterests};
    }),
    getIncomingInterests: adultCall(options, async request => {
      const user = uid(request), data = request.data ?? {};
      input(data, ['limit', 'cursor']);
      const limit = data.limit ?? 10;
      if (!Number.isInteger(limit) || limit < 1 || limit > 30) throw new HttpsError('invalid-argument', 'Invalid page');
      let after = data.cursor == null ? null : place(data.cursor);
      if (planOf(await db.doc(`memberships/${user}`).get()) !== 'deluxe')
        throw new HttpsError('permission-denied', 'premium-required', {reason: 'premiumRequired'});
      let items = [], nextCursor = null;
      // Answered people can empty a page, so read on, but only a bounded amount.
      for (let page = 0; page < 5 && !items.length; page++) {
        const query = newest(user).limit(limit);
        const docs = (await (after ? query.startAfter(...after) : query).get()).docs;
        items = (await waiting(user, docs)).map(d => {
          const {fromUid, type, specialInterestReason: reason, guessedFirst} = d.data();
          return {fromUid, type, ...(type === 'specialInterest' && reason ? {reason} : {}),
            ...(guessedFirst === true ? {guessedFirst} : {})};
        });
        nextCursor = docs.length === limit ? mark(docs.at(-1)) : null;
        if (!nextCursor) break;
        after = place(nextCursor);
      }
      return {items, nextCursor};
    }),
  };
};
