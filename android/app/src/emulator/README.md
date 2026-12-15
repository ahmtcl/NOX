# Isolated NOX Android emulator debug build

Opt in with `flutter run -d 7eba3dd0 --dart-define=NOX_USE_EMULATORS=true`.
The package is `com.nox.nox.emulator`; the existing `com.nox.nox` application and
its stored account/onboarding data remain separate. All Firebase options use the
nonexistent live project `demo-nox` and a synthetic, SDK-format-compatible key.

Start the existing emulator configuration with:

```
firebase emulators:start --project demo-nox --only auth,firestore,functions,storage
adb -s 7eba3dd0 reverse tcp:9099 tcp:9099
adb -s 7eba3dd0 reverse tcp:8080 tcp:8080
adb -s 7eba3dd0 reverse tcp:5001 tcp:5001
adb -s 7eba3dd0 reverse tcp:9199 tcp:9199
```

Use Java 21 and the existing documented `FUNCTIONS_DISCOVERY_TIMEOUT=60` when
needed. Wait for all emulator endpoints and function definitions to be ready.
Never use real accounts in this package. Local test accounts and fixtures must
only be created after verifying the demo project and loopback endpoints.

Auth, Firestore, Functions (both configured regions), and Storage are redirected
before the app/providers start. Firestore persistence is disabled in this mode.
The startup Functions read probe must succeed or return `unauthenticated`;
other errors fail closed. There is no live fallback. App Check production
activation is unchanged and is not used by this local mode; emulator results do
not validate live App Check/IAM.

Only this opt-in debug variant selects these native resources and permits HTTP
to `127.0.0.1`. Other cleartext traffic stays prohibited. Release/profile requests
with the opt-in flag fail at Gradle configuration and at the Dart mode guard.
Normal builds retain the existing native Firebase configuration and application
ID. Do not deploy rules/functions or migrate live records for this test.

Fixtures and device evidence from stage 11.2 are under the ignored
`build/stage112/` directory. The fixture clients use authenticated Firebase SDK
writes and existing callable functions for interactions, matches and independent
reveal consents; they do not write match/reveal consent records with Admin.
