# Releasing Bob Recap to TestFlight

The one-time Apple setup for this app, in order. Nothing in the repo uploads
by hand: **a push to `main` that touches `ios/**` is the release**
(`.github/workflows/testflight.yml`). The generic runbook is
`.claude/skills/release-ios/SKILL.md`; this page is the project's version
(that skill is pack-managed, so it carries no project names).

Before you start, on this Mac the release checks already pass without Apple
at all: `python3 scripts/check-release-config.py` (source) and
`bash scripts/check-release-archive.sh` (an unsigned archive, read back). Those
are the things a machine can see; signing and the install are yours. The
archive check skips the analytics key when none is set on this Mac (CI never
skips it).

## 0. Confirm the app's permanent name

The bundle id is `com.robertandrosz.recap`, set once in
`ios/Config/Base.xcconfig` (`APP_BUNDLE_ID`). The widget's id is
`com.robertandrosz.recap.widgets` and the App Group is
`group.com.robertandrosz.recap`, both derived from it.

**Registering the id with Apple (step 2) makes it permanent.** If you want a
different one, change the single `APP_BUNDLE_ID` line now, before step 2, and
use your id wherever this page says `com.robertandrosz.recap`.

## 1. Join the Apple Developer Program

Enrol at developer.apple.com (the paid Apple Developer Program). TestFlight
needs it. Also check that TestFlight is allowed on the managed work iPhone: if
your organisation's device management blocks it, write which step stopped you
in the manual check; the rest of the goal does not wait on it.

## 2. Register the identifiers

developer.apple.com → Certificates, Identifiers & Profiles → Identifiers.

1. **App Group**: `group.com.robertandrosz.recap`.
2. **App ID** `com.robertandrosz.recap`, capability App Groups, assigned to
   that group.
3. **App ID** for the widgets, `com.robertandrosz.recap.widgets` (read it from
   the project if you changed step 0: it is `<app id>.widgets`), capability App
   Groups, assigned to the same group.

An App Manager API key may not create identifiers, which is why this is by
hand.

## 3. Create the app record

App Store Connect → Apps → + → New App: platform iOS, bundle id
`com.robertandrosz.recap`, version `1.0`. The store name must be unique across
the App Store and may differ from "Bob Recap" (the name under the icon comes
from the app, not from the record).

## 4. Create an API key

Users and Access → Integrations → App Store Connect API → Team Keys → +, role
**App Manager**. Download the `.p8` once. Note the Key ID and the Issuer ID.

## 5. Store the seven GitHub secrets

Repo → Settings → Secrets and variables → Actions:

| Secret | What |
|---|---|
| `ASC_PRIVATE_KEY` | the whole `.p8` file contents |
| `ASC_KEY_ID` | the key's id |
| `ASC_ISSUER_ID` | the issuer id |
| `APPLE_TEAM_ID` | the 10-character team id (developer.apple.com → Account → Membership details) |
| `IOS_DIST_P12` | base64 of one `.p12` holding the Apple Development and Apple Distribution certificates |
| `IOS_DIST_P12_PASSWORD` | that file's password |
| `POSTHOG_PROJECT_KEY` | the public, write-only project key (PostHog → Project settings → Project API key, starts with `phc_`) |

Certificate recipe: Xcode → Settings → Accounts → Manage Certificates → + →
Apple Distribution (Apple Development is there already). Keychain Access →
login → My Certificates → ⌘-click both "Apple Development: …" and "Apple
Distribution: …" → right-click → Export 2 items… as one `.p12` with a
password. Then `base64 -i signing.p12 | gh secret set IOS_DIST_P12` and
`gh secret set IOS_DIST_P12_PASSWORD`. Delete the `.p12` afterwards.

The analytics key: `gh secret set POSTHOG_PROJECT_KEY` (paste the key when
asked).

## 6. Why `ExportOptions.plist` has no team id

`ios/Config/ExportOptions.plist` is committed with no `teamID`: the team id
stays out of the repository. The workflow copies the plist on the runner and
inserts `APPLE_TEAM_ID` into the copy for the export and the upload. For a
build from your own cable, put `DEVELOPMENT_TEAM = <id>` in the git-ignored
`ios/Config/Local.xcconfig`.

## 7. Set the analytics key

TestFlight builds take `POSTHOG_PROJECT_KEY` from the GitHub secret of that
name (section 5); the Archive step passes it as a build setting and the run
stops with a plain error if it is missing or does not start with `phc_`. The
archive read-back then refuses an app whose key is empty, unexpanded or not a
project key. A build from your own cable reads it from the git-ignored
`ios/Config/Local.xcconfig`; `Base.xcconfig` keeps the empty default. Never use
a `phx_` personal API key: that one is a secret. With the key empty the build
sends no counts (`app_opened` carries `build_number` and `build`).

## 8. Add yourself as a tester

App Store Connect → TestFlight → Internal Testing → + group → add your Apple
ID. Internal testers need no review. Install the TestFlight app on the iPhone
and sign in with that Apple ID.

## 9. Release

1. Commit a change under `ios/` and push to `main`. That is the release.
2. Watch it: `gh run list --workflow testflight.yml --limit 3`. The run's
   summary names the version and the build number (the run number).
3. Never cancel an upload in flight: a half-sent build still consumes its
   number.
4. When App Store Connect finishes processing, the build shows in the
   TestFlight app on the phone. Builds expire 90 days after upload, so push a
   fresh one before then.

## 10. After the install

Run `docs/device-spike.md` on the build (Debug-only diagnostics may need a cable
build), then the locked-phone check: add the Record control to Control Center,
lock the phone, record for 90 minutes with a call in the middle, and write the
outcome as a row on `docs/device-spike.md`.
Then run `docs/audio-route-run.md`, the three headphone checks, and fill in each row's result.
