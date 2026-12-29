'use strict';
const {createHash} = require('node:crypto');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const sharp = require('sharp');
const {checkPhoto} = require('./photo-check');
const {administrator} = require('./photo-review');
const {planOf} = require('./membership');
const {readVoice, validMessage, validSession} = require('./voice');
const {currentAge} = require('./age');
const {FOREVER, NEVER, letIn, memberCall, restricted, standingRef} = require('./standing');

// Reports for administrators, one entry per reported member: a decision is
// about a person, not about one complaint. Every decision is logged in
// `moderation`; the member only ever sees `standing`.
const DAY = 24 * 60 * 60 * 1000, DAYS = [1, 7, 30];
const PAGE = 30, SHOWN = 20, MESSAGES = 30;
// Whatever concerns children comes before everything, then the other dangerous
// ones, however few people wrote them.
const CHILDREN = ['childSafety', 'underage'];
const URGENT = [...CHILDREN, 'threat', 'scam', 'sexualContent', 'harassment'];
const REASONS = [...URGENT, 'inappropriateMessages', 'fakeProfile', 'inappropriatePhoto', 'spam', 'other'];
const refuse = reason => { throw new HttpsError('failed-precondition', reason, {reason}); };
const time = value => value?.toMillis?.() ?? 0;
const text = value => typeof value === 'string' && value.trim() ? value.trim() : null;

module.exports = ({options, uid, validUid, input}) => {
  const db = getFirestore();
  const pendingOf = user => db.collection('reports').where('reportedUid', '==', user).where('status', '==', 'pending');
  const card = profile => ({name: text(profile?.displayName), age: currentAge(profile, null)});

  async function reviewer(request, keys) {
    const user = uid(request);
    input(request.data, keys);
    await administrator(user);
    if (keys.includes('uid') && !validUid(request.data.uid)) throw new HttpsError('invalid-argument', 'Invalid member');
    return user;
  }

  // What the two wrote to each other, wherever they wrote it. Read only for
  // someone who reported the other, never for anyone else's conversations.
  async function between(reporter, reported) {
    const pair = [reporter, reported].sort().join('_');
    const newest = path => db.collection(path).orderBy('createdAt', 'desc').limit(MESSAGES).get();
    const pages = await Promise.all([db.collection(`discoverySessions/${pair}/answers`).limit(MESSAGES).get(),
      newest(`discoveryConversations/discovery_${pair}/messages`), newest(`conversations/${pair}/messages`)]);
    return pages.flatMap(page => page.docs.map(doc => doc.data()))
      .filter(m => typeof m.text === 'string' || Number.isInteger(m.voice))
      .map(m => ({byReported: (m.senderUid ?? m.userUid) === reported, text: m.text ?? '', at: time(m.createdAt),
        ...(Number.isInteger(m.voice) ? {voice: {session: pair, id: m.id, seconds: m.voice}} : {})}))
      .sort((a, b) => a.at - b.at).slice(-MESSAGES);
  }

  return {
    getReports: memberCall(options, async request => {
      await reviewer(request, []);
      const people = new Map();
      for (const doc of (await db.collection('reports').where('status', '==', 'pending').limit(500).get()).docs) {
        const {reportedUid: user, reporterUid, reason, createdAt} = doc.data();
        if (!validUid(user)) continue;
        const one = people.get(user) ?? {uid: user, by: new Set(), reasons: new Set(), since: Infinity};
        one.by.add(reporterUid); one.reasons.add(reason); one.since = Math.min(one.since, time(createdAt));
        people.set(user, one);
      }
      const has = (one, reasons) => reasons.some(reason => one.reasons.has(reason)), urgent = one => has(one, URGENT);
      const all = [...people.values()].sort((a, b) => has(b, CHILDREN) - has(a, CHILDREN) || urgent(b) - urgent(a) || b.by.size - a.by.size || a.since - b.since);
      const page = all.slice(0, PAGE);
      const profiles = page.length ? await db.getAll(...page.map(one => db.doc(`profiles/${one.uid}`))) : [];
      return {total: all.length, items: page.map((one, i) => ({uid: one.uid, ...card(profiles[i].data()),
        people: one.by.size, urgent: urgent(one), reasons: REASONS.filter(reason => one.reasons.has(reason)), since: one.since}))};
    }),

    getReport: memberCall({...options, memory: '1GiB', timeoutSeconds: 60}, async request => {
      await reviewer(request, ['uid']);
      const user = request.data.uid;
      const [pending, past, [profileDoc, standing, membership, wallet], email] = await Promise.all([pendingOf(user).limit(200).get(),
        db.collection('moderation').where('uid', '==', user).get(), db.getAll(...['profiles', 'standing', 'memberships', 'wallets'].map(name => db.doc(`${name}/${user}`))),
        getAuth().getUser(user).then(account => account.email ?? null, () => null)]);
      const docs = pending.docs.sort((a, b) => time(a.data().createdAt) - time(b.data().createdAt)).slice(0, SHOWN);
      const reporters = [...new Set(docs.map(doc => doc.data().reporterUid))].filter(validUid);
      const [names, talks] = await Promise.all([
        reporters.length ? db.getAll(...reporters.map(id => db.doc(`profiles/${id}`))) : [],
        Promise.all(reporters.map(id => between(id, user)))]);
      const profile = profileDoc.data(), photos = [];
      for (const url of (Array.isArray(profile?.photoUrls) ? profile.photoUrls : []).slice(0, 6)) {
        const small = await checkPhoto(url, user).then(async ({bytes, status}) => ({sha: createHash('sha256').update(bytes).digest('hex'), removed: status === 'rejected', bytes: (await sharp(bytes, {limitInputPixels: 50e6}).rotate()
          .resize({width: 800, height: 800, fit: 'inside', withoutEnlargement: true}).flatten().jpeg({quality: 80}).toBuffer()).toString('base64')})).catch(() => null);
        if (small) photos.push(small);
      }
      const now = standing.data();
      const plan = planOf(membership), extra = key => Math.max(0, wallet.data()?.[key] ?? 0);
      return {uid: user, ...card(profile), email, plan, planUntil: plan === 'free' || membership.data().expiresAt.toMillis() >= FOREVER.toMillis() ? null : time(membership.data().expiresAt),
        extras: {swipes: extra('swipes'), specials: extra('specials'), boosts: extra('boosts')}, exists: profileDoc.exists, photos, waiting: pending.size,
        texts: [profile?.sentence, profile?.bio, profile?.personalAnswer].map(text).filter(Boolean),
        restriction: restricted(standing) ? {status: now.status, reason: now.reason, until: now.status === 'closed' ? null : time(now.until)} : null,
        history: past.docs.map(doc => doc.data()).sort((a, b) => time(b.at) - time(a.at)).slice(0, 10)
          .map(({action, reason, days, at}) => ({action, reason: reason ?? null, days: days ?? null, at: time(at)})),
        reports: docs.map(doc => ({id: doc.id, by: reporters.indexOf(doc.data().reporterUid), reason: doc.data().reason,
          details: text(doc.data().details), at: time(doc.data().createdAt)})),
        reporters: reporters.map((_, i) => ({name: text(names[i].data()?.displayName), messages: talks[i]}))};
    }),

    // Only from a conversation with someone who reported this member.
    getReportedVoice: memberCall(options, async request => {
      await reviewer(request, ['uid', 'session', 'id']);
      const {uid: user, session, id} = request.data;
      if (!validSession(session) || !validMessage(id)) throw new HttpsError('invalid-argument', 'Invalid message');
      const {userAUid: a, userBUid: b} = (await db.doc(`discoverySessions/${session}`).get()).data() ?? {};
      if (a !== user && b !== user) throw new HttpsError('permission-denied', 'Access denied');
      const reported = await db.collection('reports').where('reportedUid', '==', user).where('reporterUid', '==', a === user ? b : a).limit(1).get();
      if (reported.empty) throw new HttpsError('permission-denied', 'Access denied');
      return readVoice(session, id);
    }),

    // `reports` names the ones that were on the screen; one that came in since
    // stays open. An administrator may also act without any report.
    decideReport: memberCall(options, async request => {
      const by = await reviewer(request, ['uid', 'action', 'reason', 'days', 'reports']);
      const {uid: user, action, reason = null, days = null, reports} = request.data, acts = action !== 'dismiss';
      if (!['dismiss', 'warn', 'suspend', 'close'].includes(action) || !Array.isArray(reports) || (!acts && !reports.length) || reports.length > SHOWN ||
          new Set(reports).size !== reports.length || !reports.every(id => typeof id === 'string' && /^[\w-]{1,128}$/.test(id)) ||
          (acts ? !REASONS.includes(reason) : reason !== null) || (action === 'suspend' ? !DAYS.includes(days) : days !== null))
        throw new HttpsError('invalid-argument', 'Invalid decision');
      if (acts) {
        // Administrators are dealt with outside the app.
        const account = await getAuth().getUser(user).catch(() => null);
        if (user === by || account?.customClaims?.admin === true) refuse('administrator');
      }
      await db.runTransaction(async tx => {
        const [standing, ...docs] = await tx.getAll(standingRef(user), ...reports.map(id => db.doc(`reports/${id}`)));
        if (docs.some(doc => doc.data()?.reportedUid !== user)) throw new HttpsError('invalid-argument', 'Invalid decision');
        if (docs.some(doc => doc.data().status !== 'pending')) refuse('changed');
        const at = FieldValue.serverTimestamp(), active = restricted(standing);
        if (action === 'warn') {
          if (active) refuse('restricted');
          tx.set(standingRef(user), {status: 'warned', reason, until: NEVER, seen: false, at});
        } else if (acts) {
          const until = action === 'close' ? FOREVER : Timestamp.fromMillis(Date.now() + days * DAY);
          // A shorter pause never cuts a longer one, or a closure, short.
          if (!active || until.toMillis() > standing.data().until.toMillis())
            tx.set(standingRef(user), {status: action === 'close' ? 'closed' : 'suspended', reason, until, seen: false, at});
        }
        for (const doc of docs) tx.update(doc.ref, {status: 'resolved', decision: action, decidedBy: by, decidedAt: at});
        tx.create(db.collection('moderation').doc(), {uid: user, action, reports, by, at, ...(acts ? {reason} : {}), ...(days ? {days} : {})});
      });
      return {done: true};
    }),

    getRestricted: memberCall(options, async request => {
      await reviewer(request, []);
      const docs = (await db.collection('standing').where('until', '>', Timestamp.now()).orderBy('until').limit(300).get()).docs
        // Not a decision of ours: someone said themselves they are under 18.
        .filter(doc => doc.data().declared !== true).slice(0, 100);
      const profiles = docs.length ? await db.getAll(...docs.map(doc => db.doc(`profiles/${doc.id}`))) : [];
      return {items: docs.map((doc, i) => ({uid: doc.id, ...card(profiles[i].data()), status: doc.data().status, reason: doc.data().reason,
        until: doc.data().status === 'closed' ? null : time(doc.data().until)}))};
    }),

    liftRestriction: memberCall(options, async request => {
      const by = await reviewer(request, ['uid']), user = request.data.uid;
      await db.runTransaction(async tx => {
        if (!restricted(await tx.get(standingRef(user)))) refuse('changed');
        tx.delete(standingRef(user));
        tx.create(db.collection('moderation').doc(), {uid: user, action: 'lift', by, at: FieldValue.serverTimestamp()});
      });
      await letIn(user);
      return {done: true};
    }),
  };
};
