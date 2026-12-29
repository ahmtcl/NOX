'use strict';
// Runs before the web pages are published (firebase.json): the stores require
// a working address on the child safety page.
const {readFileSync} = require('node:fs'), {join} = require('node:path');
if (readFileSync(join(__dirname, '../../site/cocuk-guvenligi.html'), 'utf8').includes('DESTEK-ADRESI')) {
  console.error('site/cocuk-guvenligi.html: write the support address in place of DESTEK-ADRESI first.');
  process.exit(1);
}
