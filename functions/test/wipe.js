'use strict';
/** Empties the emulator. A trigger still at work answers 409: try again. */
module.exports = async () => {
  const url = `http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${process.env.GCLOUD_PROJECT}/databases/(default)/documents`;
  let r;
  for (let i = 0; i < 40; i++) {
    r = await fetch(url, {method: 'DELETE'});
    if (r.status !== 409) break;
    await new Promise(done => setTimeout(done, 250));
  }
  if (r.status !== 200) throw Error(`Wipe failed: ${r.status}`);
};
