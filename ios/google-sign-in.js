'use strict';
// Turns on Google sign-in for iPhone. First enable the Google provider in the
// Firebase console, then download GoogleService-Info.plist of the iOS app again:
//   node ios/google-sign-in.js <the downloaded file>
// The button stays hidden on iPhone until this has run.
const {readFileSync, writeFileSync} = require('node:fs');
const {join} = require('node:path');

const text = file => readFileSync(file, 'utf8');
const value = (plist, key) => plist.match(new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`))?.[1];
const stop = message => { throw new Error(message); };

module.exports = (source, root = join(__dirname, '..')) => {
  const file = join(root, 'ios/Runner/GoogleService-Info.plist'), info = join(root, 'ios/Runner/Info.plist'),
    options = join(root, 'lib/firebase_options.dart');
  const fresh = text(source), old = text(file);
  for (const key of ['BUNDLE_ID', 'PROJECT_ID', 'GOOGLE_APP_ID'])
    if (value(fresh, key) !== value(old, key)) stop(`This file belongs to another app (${key}).`);
  const id = value(fresh, 'CLIENT_ID'), scheme = value(fresh, 'REVERSED_CLIENT_ID');
  if (!/^[\w-]+\.apps\.googleusercontent\.com$/.test(id ?? '') || scheme !== id.split('.').reverse().join('.'))
    stop('The file has no CLIENT_ID: enable the Google provider in Firebase and download it again.');

  let plist = text(info), dart = text(options);
  const eol = plist.includes('\r\n') ? '\r\n' : '\n';
  // The address Google returns to after the sign-in page.
  const entry = ['\t<key>CFBundleURLTypes</key>', '\t<array>', '\t\t<dict>', '\t\t\t<key>CFBundleURLSchemes</key>', '\t\t\t<array>',
    `\t\t\t\t<string>${scheme}</string>`, '\t\t\t</array>', '\t\t</dict>', '\t</array>', ''].join(eol);
  if (plist.includes('CFBundleURLTypes')) plist = plist.replace(/<string>com\.googleusercontent\.apps\.[^<]*<\/string>/, `<string>${scheme}</string>`);
  else plist = plist.replace('\t<key>CFBundleVersion</key>', entry + '\t<key>CFBundleVersion</key>');
  if (!plist.includes(`<string>${scheme}</string>`)) stop('Info.plist has no place for the address.');
  dart = dart.replace(/ +iosClientId:\s*'[^']*',\r?\n/, '').replace(/( +)(iosBundleId: 'com\.nox\.nox',)/, `$1iosClientId:${dart.includes('\r\n') ? '\r\n' : '\n'}$1    '${id}',${dart.includes('\r\n') ? '\r\n' : '\n'}$1$2`);
  if (!dart.includes(`'${id}'`)) stop('firebase_options.dart has no iPhone section.');
  writeFileSync(info, plist);
  writeFileSync(options, dart);
  writeFileSync(file, fresh);
};

if (require.main === module) {
  try {
    module.exports(process.argv[2] ?? stop('Name the downloaded GoogleService-Info.plist.'));
    console.log('Google sign-in is set up for iPhone.');
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
