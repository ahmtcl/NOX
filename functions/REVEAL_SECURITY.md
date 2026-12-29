# Stage 7: private consent and mutual profile access

## Authoritative state

`discoverySessions/{pairId}/serverPrivate/reveal` contains the existing
`userAWantsReveal` / `userBWantsReveal` flags. This is the sole source of
independent consent. All client reads, queries, snapshots and writes of that
subcollection are denied, including the caller's own document access.

The public session retains these fields solely as compatibility projections:
both false before mutual reveal, both true when status is `revealed`.
No public document, timestamp, notification or session-list response changes
when only one participant requests reveal. Legacy documents exposing a true
individual flag fail closed on direct session reads and request operations.
The session serializer projects only the shared result; it never copies private
consent. No second reveal state machine, new profile field or chat is introduced.

`requestProfileReveal` derives the actor from Auth, checks real participants,
canonical session ID, hiddenChat/revealed state and both canonical block
directions inside the same transaction. It only sets the caller's flag. The
second consent atomically changes the existing session to revealed; repeated
requests perform no writes. `getProfileRevealState` returns only `requested`
(own consent) and `revealed` (shared result), never counterpart flags or dates.
There is no withdrawal, timer, countdown or single-sided notification.

## Profile and photo authorization

Firestore cannot restrict individual fields in a readable document. Therefore
`publicProfiles` is now owner-readable only. `getAnonymousProfiles` provides
a bounded, authenticated anonymous allowlist for the existing Discovery/Match/
incoming-interests repository: UID, age/city and existing preference/trait data.
The existing profile-detail entry also requires server mutual-consent state;
passed or cached PublicProfile identity is never rendered there. Safety options
remain available, and authorized detail opens the protected Photo Reveal route.
It checks both block directions and excludes displayName, bio and all photo URLs.
This required security change affects the shared data source, not screen design,
normal Match creation, normal Chat repository or /chat navigation. Match lists
receive anonymous identity; real identity is available via authorized Photo Reveal.
Discovery pagination uses a bounded document-ID cursor instead of updatedAt;
blocked rows advance the cursor. It never exposes raw public document data.
The only written text it returns is `sentence`, the line a member writes for
everyone; lines with links, handles or phone numbers, or over 100 characters,
are left out. `avatar` is returned only when it is one of the drawn characters
in the fixed list. `personalAnswer` and `bio` stay private until the reveal.

`getRevealedProfile` checks session access and revealed state and reads the other
participant's existing `profiles` document. Its allowlist excludes birthDate,
personalAnswer, email, private attraction preferences and photo URLs. photoCount
is a response-only derived count, not a new stored user profile field.

`getRevealedPhoto` repeats authorization, accepts only sessionId and index,
resolves an existing photoUrls entry to a same-project Storage object under
`users/{otherUid}/`, and returns photo bytes. It never returns a download URL,
token or signed URL. Authorization is rechecked after Storage I/O. Only JPEG,
PNG and WebP up to 2 MiB are supported; at most six existing photos are loaded.
External URLs, foreign buckets and another owner's object paths fail closed.
Storage rules remain owner-only, including after reveal; the backend supplies
authorized bytes rather than broadening direct Storage access.

## UI lifecycle

Hidden Chat adds the independent request action and own saved choice. A mutual
session snapshot or mutual request response opens Photo Reveal. The photo page
uses the approved existing cream/peach/lavender background, navy serif headings,
rounded portrait card and capsule CTA. Missing photos use an explicit empty
state, never a generated avatar or a pre-reveal blur. Live closure or session
permission failure removes loaded identity. Returning pops to the same mounted
Hidden Chat; direct entry returns to the same deterministic conversation route.
The existing message history is not moved, copied or replaced.

## Verification

From the root, with Node 22 and Java 21+:

```
$env:FUNCTIONS_DISCOVERY_TIMEOUT = '60'
firebase emulators:exec --only 'auth,firestore,functions,storage' --project demo-nox "npm --prefix functions run test:emulator"
firebase emulators:exec --only firestore --project demo-nox "node test/discovery_block_rules_test.cjs"
```

The combined suite uses real Auth emulator ID tokens, callable HTTP requests,
actual transactions, Firestore rules REST requests and a real Storage emulator
object for byte retrieval and forbidden direct reads. Flutter fixtures verify
UI behavior only; they are not production security evidence. App Check is
enforced in production and disabled only in the Functions emulator, so live
App Check, IAM and target bucket configuration require separate validation.

## Mandatory pre-release audit and coordinated migration

No live deployment, migration or token revocation was performed in this task.

1. Inventory legacy session documents with individual reveal flags. In a trusted
   Admin transaction move consent into the serverPrivate document, preserving
   only valid participant consent; normalize public projection to false/false
   until both consents are valid, then revealed/true/true. Review closed and
   historical revealed records individually. Do not infer consent from client
   UI or overwrite closed state. Back up and audit before changing live data.
2. Audit canonical block IDs as required by Stage 5.1/6.1. Noncanonical legacy
   blocks require trusted migration; otherwise exists checks cannot see them.
3. Audit public/private profile copies, existing photo URLs and bucket object
   ownership. Remove unnecessary identity/URL copies from publicProfiles after
   confirming the canonical private profile contains the legitimate data.
4. **Revoke legacy Firebase download tokens / existing signed links.** Changing
   Firestore or Storage rules does not make a previously distributed bearer URL
   secret. Third-party/public photo hosts cannot satisfy access control here;
   migrate those photos to protected same-project owner paths, or leave them
   unsupported. Do not claim live photo privacy until this audit and revocation
   are complete. Previously downloaded copies cannot be remotely recalled.
5. Publish the new callable endpoints, corresponding Firestore rules and the new
   app together. Old clients' direct public profile reads will intentionally fail
   closed after the rule change; no permissive backward-compatibility fallback.
   Verify release App Check registration, region europe-west1, Admin Storage IAM,
   actual storage bucket suffix and valid profile/photo types in the target project.
6. Regenerate the existing question ID deployment manifest as before. No new
   question bank, new chat collection or profile schema field is required.

Security verified locally is not equivalent to a live rollout. Legacy exposed
requests and already distributed photo URLs are release blockers until audited.

## One photo in discovery, by guessing

A member may let strangers see their first photo: `preferences/{uid}.photoInDiscovery`,
written by its owner only, absent means no. Discovery cards then carry `photo: true`
and `getDiscoveryPhoto` returns the picture. Everything else in this document still
holds: other photos, bio and storage paths wait for the mutual reveal.

- The server renders the picture. `frosted` and `half` are made from 14 and 30 pixels
  of width, so the detail is gone before anything is sent; `clear` is re-encoded and
  loses its metadata.
- Guesses are kept in `photoGuesses/{viewer}_{target}`, which no client can read or
  write. A right guess or the second miss opens the photo. `{open: true}` is accepted
  only when the member's answers leave nothing to guess.
- Consent, visibility, both gender preferences and blocks are checked before the photo
  is read and again before it is released.
- The target learns `guessedFirst` only with an interest that was sent, never of a miss.
- `answer-ids.json` mirrors `profile_setup_catalog.dart`; `test/discovery_photo_test.dart`
  fails when they differ.

## The verified mark

`verification.js` gives a member a random pose, takes one selfie and lets an
administrator compare it with the approved profile photos. The mark means only that
the first photo is of the person who took the selfie. It proves neither a name nor
an age.

- `verified: true` is added by the server to a profile it sends. `verifications/{uid}`
  and the selfie in Storage can be read or written by no client.
- The decision keeps the hashes of the pictures that were compared. Another first
  photo, or one that is held after a report, has no mark.
- The selfie is deleted with the decision and with the account. No face data is
  computed or stored; a person compares.
- A pose lasts 15 minutes. The app opens the camera, but a changed app could send any
  picture: the random pose is what makes an old one unlikely to fit.

## Every photo is checked before anyone else sees it

`photo-check.js` judges the exact bytes once and keeps the verdict in `photoChecks`,
which no client can read or write. `getDiscoveryPhoto` releases only `ok`,
`getRevealedPhoto` also `noFace`; every other state, including a failed check, stays
closed. A replaced file has different bytes and is judged again.

- Cloud Vision looks for nudity, violence and whether there is a face. It needs the
  **Cloud Vision API enabled** in the project. The first 1,000 checks a month per
  feature are free, then paid. At most 40 checks per member and day.
- The same picture on another account, or one resembling a held photo, goes to `review`.
- A report for `inappropriatePhoto` or `fakeProfile` holds the photos its sender has
  really seen. A photo a person has cleared is not held again.
- `photo-review.js` shows what waits to administrators, in the app under Settings.
  Look at it regularly: held photos stay hidden until then. `node scripts/set-admin.js
  <email or uid>` gives the right, `--remove` takes it away. The server reads the
  account on every call, so the app's menu row alone opens nothing.
- A decision names the exact bytes that were looked at and records who made it. A
  photo replaced meanwhile is judged on its own.
- `node scripts/review-photos.js` does the same from a terminal.
- Not covered: proving that the member is the person in the photo, and telling whether
  someone in a photo is under age. Vision reports neither.
- In the Functions emulator no picture leaves the machine.

## Inbox

`inbox/{uid}/chats/{sessionId}` is written by the triggers in `inbox.js` and holds the
stage, whose turn it is, the beginning of the last message and an unread count. Only
its owner reads it and may only set `unread` to 0. It goes away for both when the
conversation is closed, blocked or erased. A one-sided wish to reveal never shows up.

## Breaks and incognito

`visibility` on `publicProfiles/{uid}` is written by `setVisibility` alone; the owner can
read it, and discovery never returns it. On a break a member is not found, finds nobody
and gets no notifications; only their matches learn that they are away, never until
when. Incognito needs Deluxe on every read: without the plan the member is hidden from
everyone and finds nobody until they choose again, so nobody is opened up unasked.

## Discovery in another city

`trip` on `publicProfiles/{uid}` is a province and an end seven days later, written by
`setTrip` alone and only with Deluxe. While it lasts discovery measures from that
province; the plan is checked again on every read. Others see the member's own city and,
next to it, where they are headed, never until when. No phone position is involved.

## Voice messages

A voice opens with the photos: `sendVoice` needs a `revealed` session. The server checks
that the file is one sound track of at most a minute, blanks notes about the phone, and
keeps it at `voices/{session}/{message}.m4a`, which no Storage rule opens. `getVoice`
checks membership and blocks on every play. A voice counts towards the same message
rate, disappears with either account, and an administrator can hear it only in a
conversation whose other side reported the member (`getReportedVoice`).

## Message rate and hurtful words

A member can send 20 messages a minute, in all chats together. The rules accept a
message only in the same commit as its count in `messageRates/{uid}`, which names that
one message, so a changed app cannot send without counting. Hurtful words, requests for
money and links are recognised by a fixed list on the phone; nothing is sent anywhere,
stored or refused because of it.

## Phone notifications

`push.js` sends only a fixed sentence per kind and the name of the list to open: no
name, no message, no id, since it passes through Google and Apple and lies on a lock
screen. `devices/{hash}` belongs to whoever signed in last on that phone and is
readable by nobody. Unknown tokens are deleted when sending fails. The emulator has no
messaging service, so there the messages land in `pushOutbox`, which production never
writes.

## Reports and restricted accounts

Reports are write-only for members. Administrators read them through `getReports`
and `getReport`; the messages shown are only those between the reported member and
someone who reported them. `decideReport` writes `standing/{uid}`, logs the decision
in `moderation` and closes only the reports that were on the screen.

`members.js` lets an administrator act on any member without a report: find them,
hide a photo, clear profile texts, give a plan or extras, or erase the account. Every
change is logged in `moderation`. Administrators cannot restrict or erase each other
or themselves. Erasing only keeps the address out when the account was restricted
first. No callable shows a chat that nobody reported.

While `standing/{uid}.until` lies in the future, `memberCall` in `standing.js` refuses
every callable (only `deleteAccount` stays open), `inGoodStanding()` in
`firestore.rules` refuses every read and write except the member's own `standing`
document, and other members no longer see the account. New callables must be created
with `memberCall`. If such an account is erased, a hash of its email address stays in
`barred`, and `keepBarredOut` carries the restriction over to a new profile.
