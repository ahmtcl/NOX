'use strict';
// Province centres. Distance is measured between cities: NOX never asks a
// phone for its position.
const cities = require('./cities.json');
const aliases = {afyon: 'afyonkarahisar', antep: 'gaziantep', urfa: 'sanliurfa', maras: 'kahramanmaras',
  icel: 'mersin', izmit: 'kocaeli', adapazari: 'sakarya', antakya: 'hatay', dersim: 'tunceli'};
// Same matching as cityId in lib/features/discovery/domain/cities.dart.
function cityId(typed) {
  if (typeof typed !== 'string') return null;
  for (const part of typed.split(/[,/()-]/)) {
    const letters = part.toLocaleLowerCase('tr').normalize('NFD').replace(/ı/g, 'i').replace(/[^a-z]/g, '');
    const id = Object.hasOwn(aliases, letters) ? aliases[letters] : letters;
    if (Object.hasOwn(cities, id)) return id;
  }
  return null;
}
function distanceKm(a, b) {
  const rad = d => d * Math.PI / 180, [la, oa] = cities[a], [lb, ob] = cities[b];
  const h = Math.sin(rad(lb - la) / 2) ** 2 + Math.cos(rad(la)) * Math.cos(rad(lb)) * Math.sin(rad(ob - oa) / 2) ** 2;
  return 2 * 6371 * Math.asin(Math.sqrt(h));
}
module.exports = {cities, cityId, distanceKm};
