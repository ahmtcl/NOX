# Stage 6.1 Discovery backend

Stage 7 adds private consent and protected profile/photo endpoints; see
[REVEAL_SECURITY.md](REVEAL_SECURITY.md) for the current release requirements.
Run the combined security suite with Auth, Firestore, Functions **and Storage**
emulators. The original Stage 6.1 creation/listing contract below is retained.

These two callable endpoints use the existing `discoverySessions`, `matches`,
`interactions` and canonical `blocks/{blockerUid}_{blockedUid}` documents.
They do not expose a block lookup API. Admin SDK bypasses Firestore rules, so
authorization is enforced explicitly within backend transactions.

- `startDiscoverySession`: authenticated caller must be one of the pair. The
  canonical active Match must name exactly the pair, both canonical interaction
  documents must contain the matching from/to UIDs and like/specialInterest,
  and neither block direction may exist. One transaction creates or reuses the
  deterministic session; existing progress, dates and questions are preserved.
- `listDiscoverySessions`: derives UID from the verified Auth token, accepts
  only limit (1–50) and optional document-ID cursor, queries participant fields,
  checks both block directions, and returns only the session DTO. Exceptions
  remain errors; blocked rows are intentionally excluded.

Pagination scans at most one bounded page per participant query. The returned
cursor advances over blocked rows, even when the visible page is empty.
Flutter currently requests the first 50 candidate sessions; it has no load-more
UI. Within that page it orders visible sessions by updatedAt. The backend
supports continuation through nextCursor. This is a result limit, not an
unbounded collection listing or a global most-recent-50 guarantee.

Direct client session creation remains forbidden by rules. Existing document
read/watch, answer submission, safe question advancement and Hidden Chat use
the existing Firestore rules, including reverse blocks. Match creation additionally
requires caller participation and the canonical pair ID. Normal Chat repository
and interaction repository behavior are unchanged.

`question-ids.json` is a generated deployment manifest of IDs in the existing
Dart 45-question bank, not a separate question bank or new question text.
Run `npm --prefix functions run generate:questions`; Firebase predeploy does
the same. `node functions/scripts/question-manifest.js --check` checks drift.

## Local verification

Install dependencies with `npm --prefix functions ci` (Node 22).
Use Java 21 or newer and run from the project root in PowerShell:

```
$env:FUNCTIONS_DISCOVERY_TIMEOUT = '60'
firebase emulators:exec --only 'auth,firestore,functions' --project demo-nox "npm --prefix functions run test:emulator"
firebase emulators:exec --only firestore --project demo-nox "node test/discovery_block_rules_test.cjs"
```

Callable tests obtain real Auth emulator ID tokens and invoke HTTP callable
endpoints with actual Admin transactions. Rules tests exercise REST requests
against the real Firestore rules emulator; their unsigned emulator tokens are
not production credentials. Test code refuses to run against a live project.
App Check is enforced in production and disabled only in the local Functions
emulator. The one exception is `deleteAccount`: the web page in `site/` calls it
too, and a sign-in from the last ten minutes protects it instead. These tests do **not** verify live App Check configuration.

## Before a separately authorized deployment

No deployment is performed by this change. Configure Functions Node 22 and
europe-west1 in the intended Firebase project, inspect service-account access,
and verify App Check activation and provider registration for the release app.
The Flutter callable client uses the same region and existing Firebase Auth.
Rebuild the app with the new cloud_functions dependency. Deploy the callable
endpoints and corresponding rules as one coordinated release before enabling
this app version; there is no insecure fallback when the backend is missing.

Audit legacy block documents before release. Both rules and backend deliberately
use canonical IDs: old arbitrary-ID records require a trusted Admin migration
to `{blockerUid}_{blockedUid}`. Preserve source records until verified; do not
perform this migration from a client or expose private lists. Also audit legacy
Match/interaction/session participant IDs and fields; malformed records fail
closed instead of granting access. Underscore-containing UIDs can make legacy
concatenated pair IDs collide. The backend verifies stored participants and
denies mismatches, but this existing ID convention may require a separately
planned migration for custom UID populations.

No schema migration is otherwise required for valid existing sessions. Existing
closed sessions are reused as closed; restart and reveal features are outside
Stage 6.1. Production indexes, App Check and deployment permissions must be
verified in the target environment; emulator success is not a live deployment.
