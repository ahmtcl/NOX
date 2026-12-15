'use strict';
const fs = require('node:fs');
const path = require('node:path');
// Deployment artifact from the existing Dart bank; no second question bank.
const source = fs.readFileSync(path.join(__dirname, '../..', 'lib/features/discovery/domain/discovery_question_pool.dart'), 'utf8');
const matches = [...source.matchAll(/id:\s*'([^']+)'[\s\S]*?category:\s*DiscoveryQuestionCategory\.(\w+)/g)];
const bank = Object.fromEntries(['character', 'lifestyle', 'connection'].map(category => [category, matches.filter(m => m[2] === category).map(m => m[1])]));
if (matches.length !== 45 || new Set(matches.map(m => m[1])).size !== 45 || Object.values(bank).some(ids => ids.length !== 15)) throw Error('Existing Dart question bank must contain 45 unique IDs / 15 per category');
const target = path.join(__dirname, '../question-ids.json');
const content = JSON.stringify(bank, null, 2) + '\n';
if (process.argv.includes('--check')) {
  if (fs.readFileSync(target, 'utf8') !== content) throw Error('Run npm run generate:questions before deployment');
} else fs.writeFileSync(target, content);
