'use strict';
const {HttpsError} = require('firebase-functions/v2/https');
const {cities, cityId, distanceKm} = require('./cities');

// Each plan includes the filters of the ones before it.
const tiers = {free: ['distanceKm'],
  basic: ['minAge', 'maxAge', 'cities', 'interests'],
  deluxe: ['activeRecently', 'withPhoto', 'minCommon', 'conversationStyles', 'lifeGoals']};
const answers = ['personalityTraits', 'freeTimePreferences', 'datePreferences', 'conversationStyles',
  'lifeGoals', 'musicPreferences', 'travelStyles', 'connectionValues'];
const ACTIVE = 3 * 24 * 60 * 60 * 1000;

// Checks the request and keeps what the plan includes. Filters of a plan that
// has ended are dropped, so an old choice on the phone never breaks discovery.
function parse(raw, plan) {
  if (raw === undefined || raw === null) return {};
  const bad = () => { throw new HttpsError('invalid-argument', 'Invalid filter'); };
  const known = Object.values(tiers).flat();
  if (typeof raw !== 'object' || Array.isArray(raw) || Object.keys(raw).some(k => !known.includes(k))) bad();
  const int = (k, min, max) => { if (raw[k] !== undefined && !(Number.isInteger(raw[k]) && raw[k] >= min && raw[k] <= max)) bad(); };
  const list = (k, max) => { if (raw[k] !== undefined && !(Array.isArray(raw[k]) && raw[k].length <= max &&
    raw[k].every(v => typeof v === 'string' && /^[A-Za-z0-9]{1,40}$/.test(v)))) bad(); };
  const flag = k => { if (raw[k] !== undefined && typeof raw[k] !== 'boolean') bad(); };
  int('distanceKm', 0, 1000); int('minAge', 18, 80); int('maxAge', 18, 80); int('minCommon', 1, 10);
  list('cities', 81); list('interests', 60); list('conversationStyles', 40); list('lifeGoals', 40);
  flag('activeRecently'); flag('withPhoto');
  if ((raw.minAge ?? 18) > (raw.maxAge ?? 80) || raw.cities?.some(c => !Object.hasOwn(cities, c))) bad();
  const allowed = [...tiers.free, ...(plan === 'free' ? [] : tiers.basic), ...(plan === 'deluxe' ? tiers.deluxe : [])];
  return Object.fromEntries(allowed.filter(k => raw[k] !== undefined && raw[k] !== false && raw[k]?.length !== 0).map(k => [k, raw[k]]));
}

// `mine` is the caller's private profile, `person` the public card.
function passes(filter, mine, {person, profile, activeAt}) {
  const f = filter, has = (key, wanted) => person[key]?.some?.(v => wanted.includes(v)) ?? false;
  // Someone on their way to a city counts there as well as at home.
  const places = [cityId(person.city), person.trip].filter(Boolean);
  const here = f.distanceKm === undefined ? null : cityId(mine?.city);
  // Without a known city of one's own there is nothing to measure from.
  if (here && !places.some(there => distanceKm(here, there) <= f.distanceKm)) return false;
  if (person.age < (f.minAge ?? 18) || ((f.maxAge ?? 80) < 80 && person.age > f.maxAge)) return false;
  if (f.cities && !places.some(city => f.cities.includes(city))) return false;
  if (f.interests && !answers.some(k => has(k, f.interests))) return false;
  if (f.conversationStyles && !has('conversationStyles', f.conversationStyles)) return false;
  if (f.lifeGoals && !has('lifeGoals', f.lifeGoals)) return false;
  if (f.withPhoto && !(Array.isArray(profile?.photoUrls) && profile.photoUrls.length)) return false;
  if (f.activeRecently && !(activeAt?.toMillis?.() > Date.now() - ACTIVE)) return false;
  if (f.minCommon) {
    const common = answers.reduce((n, k) => n + (person[k] ?? []).filter(v => mine?.[k]?.includes?.(v)).length, 0);
    if (common < f.minCommon) return false;
  }
  return true;
}
module.exports = {parse, passes};
