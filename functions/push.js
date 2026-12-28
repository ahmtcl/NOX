'use strict';
const {createHash} = require('node:crypto');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {getMessaging} = require('firebase-admin/messaging');
const {onDocumentWritten} = require('firebase-functions/v2/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {logger} = require('firebase-functions/v2');
const {memberCall, restricted} = require('./standing');
const {modeOf} = require('./visibility');

// Phone notifications. They pass through Google and Apple and lie on a lock
// screen, so they never carry a name, a text or an id: only that something
// happened, and which list to open.
//   devices/{hash of the token}   uid, token, language, at
//   notificationSettings/{uid}    a kind set to false is not sent
const TEXTS = {
  messages: {open: 'room', tr: 'Sohbet Odası’nda sana yeni bir söz var.', en: 'There is a new word for you in the chat room.'},
  turns: {open: 'room', tr: 'Sıra sende. Bir sohbet seni bekliyor.', en: 'Your turn. A conversation is waiting for you.'},
  matches: {open: 'matches', tr: 'Yeni bir eşleşmen var. İlk sözü kim söyleyecek?', en: 'You have a new match. Who says the first word?'},
  reveals: {open: 'room', tr: 'Bir perde kalktı: artık birbirinizi görebilirsiniz.', en: 'A curtain has lifted: you can see each other now.'},
};
const DEVICES = 10;
const GONE = ['messaging/registration-token-not-registered', 'messaging/invalid-registration-token'];

const build = (kind, language) => ({
  notification: {title: 'NOX', body: TEXTS[kind][language]},
  data: {open: TEXTS[kind].open},
  // One entry per kind: a later one takes the place of the earlier.
  android: {priority: 'high', collapseKey: kind, notification: {tag: kind, channelId: 'chats'}},
  apns: {headers: {'apns-collapse-id': kind}, payload: {aps: {sound: 'default'}}},
});

/** Never fails: a notification that is lost must not stop anything else. */
async function notify(user, kind) {
  try {
    const db = getFirestore();
    const [settings, standing, card] = await db.getAll(...['notificationSettings', 'standing', 'publicProfiles'].map(name => db.doc(`${name}/${user}`)));
    if (settings.data()?.[kind] === false || restricted(standing) || modeOf(card.data()) === 'away') return;
    const devices = (await db.collection('devices').where('uid', '==', user).limit(DEVICES).get()).docs;
    if (!devices.length) return;
    const messages = devices.map(doc => ({token: doc.data().token, ...build(kind, doc.data().language === 'en' ? 'en' : 'tr')}));
    // There is no emulator for the messaging service; tests read this instead.
    if (process.env.FUNCTIONS_EMULATOR === 'true') {
      await Promise.all(messages.map(message => db.collection('pushOutbox').add({uid: user, kind, message, at: FieldValue.serverTimestamp()})));
      return;
    }
    const {responses} = await getMessaging().sendEach(messages);
    await Promise.all(responses.map((r, i) => {
      if (r.success) return null;
      if (GONE.includes(r.error?.code)) return devices[i].ref.delete();
      logger.warn('Notification not sent', {code: r.error?.code});
      return null;
    }));
  } catch (error) {
    logger.error('Notification failed', {code: error.code ?? error.message});
  }
}

module.exports = {
  notify,
  callables: ({options, uid, input}) => ({
    // A phone belongs to whoever signed in last.
    registerDevice: memberCall(options, async request => {
      const user = uid(request), {token, language} = request.data ?? {};
      input(request.data, ['token', 'language']);
      if (typeof token !== 'string' || !/^[\x21-\x7e]{20,4096}$/.test(token) || !['tr', 'en'].includes(language))
        throw new HttpsError('invalid-argument', 'Invalid device');
      const db = getFirestore(), id = createHash('sha256').update(token).digest('hex');
      await db.doc(`devices/${id}`).set({uid: user, token, language, at: FieldValue.serverTimestamp()});
      const all = (await db.collection('devices').where('uid', '==', user).get()).docs
        .sort((a, b) => b.data().at.toMillis() - a.data().at.toMillis());
      await Promise.all(all.slice(DEVICES).map(doc => doc.ref.delete()));
      return {done: true};
    }),
    pushMatch: onDocumentWritten({document: 'matches/{id}', region: options.region, maxInstances: options.maxInstances}, async event => {
      const before = event.data.before.data(), after = event.data.after.data();
      if (after?.status !== 'active' || before?.status === 'active') return;
      await Promise.all([after.userAUid, after.userBUid].filter(user => typeof user === 'string' && user && !user.includes('/')).map(user => notify(user, 'matches')));
    }),
  }),
};
