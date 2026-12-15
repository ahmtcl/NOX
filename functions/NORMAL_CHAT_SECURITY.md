# Normal Match / Chat security (stage 8.1)

Creation uses the existing `europe-west1` callable deployment and Auth/App Check
configuration: `createNormalMatch` and `createNormalConversation`. Neither is a
general block-status lookup. Inputs contain only a pair; the actor comes from
verified callable Auth. All client Match/Conversation creation is denied.

Both functions transact on canonical sorted pair IDs, verify reciprocal
`interactions` identities and types, and inspect both block directions. Reuse
also requires authorization; old participant/reference mismatches fail closed.
Conversation creation requires an active Match. Existing documents/history are
never overwritten or deleted by these operations. Missing mutual interest yields
`match: null` only when no existing Match needs validation. Other denials are
generic and do not reveal the other user's private block data.
Absent reciprocal interest, the operation returns the same no-Match result
regardless of reverse block state, preventing a free block-status lookup.

Normal message rules authorize the canonical parent, active canonical Match,
reciprocal interests, and both canonical block paths. These checks depend on the
fixed conversation path rather than message-result fields, allowing existing
`createdAt desc / limit / startAfterDocument` queries and realtime listeners.
The seven distinct dependency reads fit Firestore's ten-call request/query limit.
Messages require `senderUid == auth.uid`, matching message/conversation IDs,
non-whitespace text (including Unicode separators), max 1000 characters, and
server `createdAt`/`updatedAt`. Client update/delete is always denied.
Write guards use `getAfter`/`existsAfter` so an atomic block/interest revocation
plus message cannot be authorized against the old pre-batch state.
No new Conversation `closed` state is introduced: authorization follows Match/blocks.

## Mandatory data audit before live enablement

Rules cannot query arbitrary legacy block IDs. Normal operations default-deny
unless the **admin-only** document `serverSecurity/normalChat` contains
`canonicalBlocksReady: true`. This is a migration certification, not a client
setting or a substitute for either direction's block check. Creation functions
also query block fields to reject legacy records even after certification.
If such a legacy record is observed, the server invalidates the certification
before denying the operation, so message rules also become restrictive again.

1. Back up existing Match, Conversation, Message, interaction and block data.
   Keep the gate missing/false. Do not set it from a client or skip this audit.
2. Using a trusted Admin process, scan all block records, including randomly
   named IDs and malformed records. Validate blocker/blocked UIDs and map each
   valid directed pair to `blocks/{blockerUid}_{blockedUid}`. Detect underscore
   delimiter collisions before any repair; preserve the current ID contract.
3. For legacy valid blocks, copy the canonical record with preserved provenance
   and original creation time; verify that both representations agree. Retain a
   backup/archive. Unresolved/malformed/colliding records keep the gate false.
   Plan reviewed legacy archival/removal separately: leaving duplicate legacy
   documents in `blocks` will continue blocking callable reuse even after a
   canonical unblock. No live migration or deletion is performed by this change.
4. Audit historical Match/Conversation pairs and references against canonical
   IDs, active status and reciprocal interaction identities. Do not auto-activate
   or overwrite invalid records; repair only with independently verified data.
   Existing message documents lacking `createdAt` are excluded by the ordered
   query; any backfill needs verified timestamps, not invented history.
5. Ensure every trusted writer/import writes canonical blocks and maintains the
   certification. Disable the gate before importing unaudited legacy records.
   Only after the full block audit is clean may an administrator certify it.

## Release order (not executed)

Deploy the new callables and Firestore rules as a coordinated release with the
Flutter callable client update. Keep the gate false during migration and prevent
older direct-write clients from continuing creation. Verify region, App Check
registration, restricted IAM and production query/index requirements. Run a
staging smoke test with two real accounts and both block directions; then enable
the gate after the audit. Rollback must keep restrictive rules/the gate false;
do not restore permissive message access. Stage 7 profile/token migration and
reveal release requirements still apply independently.

The real Emulator suite uses signed-in **client** Firestore SDKs for message
reads/writes, pagination and onSnapshot. Admin SDK is used only for fixtures and
authoritative state changes. SDK is a dev dependency, pinned to the Node 22
compatible v12 App version to prevent incompatible peer copies.

Emulator finding: an idle raw SDK listener did not invalidate after a dependent
block change; a query shared with that active target could reuse its prior
snapshot. Independent server requests were denied. Therefore the Dart repository requires a server-only read of
the rules-protected Conversation before every message delivery, plus a 5-second
idle authorization check. Permission denial closes the stream; controller/UI
already hide cached messages on that error. All parent/message fetches explicitly
use `Source.server`; network failure is not an unblocked result. Transient guard
network errors never release a new batch and allow a later authorized retry.

The Emulator SDK tests exercise these same parent-read permissions and confirm
both idle revocation and suppression of new post-block deliveries. Dart unit
tests separately verify repository integration; they are not presented as live
Flutter security tests. Idle UI revocation is bounded by the next successful
server check (normally the 5-second interval), not instantaneous; the guard adds
one parent read per snapshot and up to 12 idle reads/minute per open chat. Keep
the server rules as the authority and verify listener behavior/cost on staging.

References:
- https://firebase.google.com/docs/firestore/security/rules-query
- https://firebase.google.com/docs/firestore/security/rules-structure
- https://firebase.google.com/docs/reference/rules/rules.firestore
