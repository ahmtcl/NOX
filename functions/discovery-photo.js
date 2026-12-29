'use strict';
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');
const {restricted} = require('./standing');
const {adultCall} = require('./age');
const sharp = require('sharp');
const questions = require('./answer-ids.json');
const {hasContact, showsPhoto, wants} = require('./people');
const {checkPhoto, checkRef} = require('./photo-check');
const {findable} = require('./visibility');

// Two guesses at most: a miss clears half of the frost, the second all of it.
const GUESSES = 2;
// Pixels across that survive. The rest is gone before anything is sent.
const FROST = {frosted: 14, half: 30};

const known = (card, {field, options}) => (Array.isArray(card?.[field]) ? card[field] : []).filter(id => options.includes(id));
// Same rule as guessesAbout() in member_guess.dart: the personality is a
// question only when a sentence stands on the card in its place.
function guessable(card) {
  const sentence = typeof card?.sentence === 'string' ? card.sentence.trim() : '';
  const shown = sentence && sentence.length <= 100 && !hasContact(sentence);
  return Object.entries(questions).some(([name, question]) =>
    (name !== 'personality' || shown) && known(card, question).length > 0);
}

// Always a new picture, so location and camera data never leave the server.
async function render(bytes, level) {
  try {
    const photo = sharp(bytes, {limitInputPixels: 50e6}).rotate();
    if (level === 'clear')
      return await photo.resize({width: 1080, height: 1440, fit: 'inside', withoutEnlargement: true}).flatten().jpeg({quality: 82}).toBuffer();
    const few = await photo.resize({width: FROST[level]}).flatten().png().toBuffer();
    return await sharp(few).resize({width: 360, kernel: 'cubic'}).blur(level === 'half' ? 6 : 14).jpeg({quality: 70}).toBuffer();
  } catch (_) {
    throw new HttpsError('failed-precondition', 'Unsupported photo');
  }
}

module.exports = ({options, uid, validUid, input}) => {
  const db = getFirestore();
  const deny = () => { throw new HttpsError('permission-denied', 'Access denied'); };

  // Only the very first look may meet a photo that was never judged.
  async function access(tx, viewer, target, {judged = true} = {}) {
    const guessRef = db.doc(`photoGuesses/${viewer}_${target}`);
    const [card, profile, preferences, mine, myPreferences, ab, ba, standing, guess] = await tx.getAll(
      ...[`publicProfiles/${target}`, `profiles/${target}`, `preferences/${target}`, `profiles/${viewer}`, `preferences/${viewer}`,
        `blocks/${viewer}_${target}`, `blocks/${target}_${viewer}`, `standing/${target}`].map(path => db.doc(path)), guessRef);
    if (ab.exists || ba.exists || restricted(standing) || !(await findable((...refs) => tx.getAll(...refs), viewer, [card])).has(target) || !showsPhoto(preferences.data(), profile.data()) ||
        !wants(preferences.data(), {gender: mine.data()?.gender}) || !wants(myPreferences.data(), {gender: profile.data().gender})) deny();
    const url = profile.data().photoUrls[0];
    if (judged && (await tx.get(checkRef(url, target))).data()?.status !== 'ok') deny();
    return {card: card.data(), url, guessRef, state: guess.data()};
  }

  return {
    // The first photo of someone in discovery, as clear as the caller's
    // guesses made it. Without a guess it only looks; it never gets clearer.
    getDiscoveryPhoto: adultCall({...options, memory: '512MiB'}, async request => {
      const viewer = uid(request), data = request.data;
      input(data, ['uid', 'question', 'option', 'open']);
      const guessing = data.question !== undefined || data.option !== undefined;
      const question = Object.hasOwn(questions, data.question ?? '') ? questions[data.question] : null;
      if (!validUid(data.uid) || data.uid === viewer || (guessing && !question?.options.includes(data.option)) ||
          (data.open !== undefined && (data.open !== true || guessing)))
        throw new HttpsError('invalid-argument', 'Invalid guess');
      const first = await db.runTransaction(tx => access(tx, viewer, data.uid, {judged: false}));
      const {status, bytes: original} = await checkPhoto(first.url, data.uid);
      if (status !== 'ok') deny();
      const {url, state} = await db.runTransaction(async tx => {
        const {card, url, guessRef, state} = await access(tx, viewer, data.uid);
        if (url !== first.url) deny();
        let next = state ?? {missed: [], open: false, first: false};
        if (!next.open && guessing) {
          if (known(card, question).includes(data.option)) next = {...next, open: true, first: next.missed.length === 0};
          else if (!next.missed.includes(data.option)) {
            const missed = [...next.missed, data.option];
            next = {...next, missed, open: missed.length >= GUESSES};
          }
        } else if (!next.open && data.open) {
          // Only for people whose answers leave nothing to guess.
          if (guessable(card)) deny();
          next = {...next, open: true};
        }
        if (next !== state && (guessing || data.open))
          tx.set(guessRef, {viewerUid: viewer, targetUid: data.uid, missed: next.missed, open: next.open, first: next.first,
            updatedAt: FieldValue.serverTimestamp()});
        return {url, state: next};
      });
      const level = state.open ? 'clear' : state.missed.length ? 'half' : 'frosted';
      const bytes = await render(original, level);
      // Consent or a block may have changed while the photo was read.
      if ((await db.runTransaction(tx => access(tx, viewer, data.uid))).url !== url) deny();
      return {level, missed: state.missed, first: state.first, bytes: bytes.toString('base64')};
    }),
  };
};
