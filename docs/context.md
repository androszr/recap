<!-- BEGIN DARK ARMY PACK — managed, edits here are overwritten -->
# Project context — recap

Ground truth for every agent in `.claude/agents/`. Read this first, before
exploring the tree. If something here contradicts the code, the code wins —
say so in your report rather than silently working around it.

Three sections here are read by machinery, not only by people, so keep their
shape: the **Identity** table (gates), the **Reviewers** table (which domain
reviewer fires on which paths) and the **Conventions** list (what the
preflight, the verifier and the reviewers enforce).

Fill this file in. Dark Army keeps it in step with its agent pack only until
the project edits it: from the first edit on, a resync leaves the whole file
alone, whatever the marker line above says. To take a newer template later,
delete the file and resync.

## Identity

| Field | Value |
|---|---|
| `src_dir` | `ios/` |
| Framework | SwiftUI app for iPhone (iOS 26.0+) with a WidgetKit extension, built with Xcode 27.3 |
| Package manager | Swift Package Manager via the Xcode project (one package: posthog-ios, pinned exact) |
| `ios_build_gate` | `xcodebuild build -project ios/Recap.xcodeproj -scheme Recap -destination 'generic/platform=iOS Simulator' -quiet` |
| `ios_test_gate` | `xcrun simctl bootstatus 'iPhone 16' -b && xcodebuild test -project ios/Recap.xcodeproj -scheme Recap -destination 'platform=iOS Simulator,name=iPhone 16' -quiet` |
| `ios_a11y_gate` | `xcrun simctl bootstatus 'iPhone 17' -b && xcodebuild test -project ios/Recap.xcodeproj -scheme RecapAccessibility -destination 'platform=iOS Simulator,name=iPhone 17' -quiet` |
| `entitlements_gate` | `python3 scripts/check-entitlements.py` |
| `privacy_gate` | `python3 scripts/check-privacy-strings.py` |
| `release_config_gate` | `python3 scripts/check-release-config.py` |
| `guards_test_gate` | `python3 -m unittest discover -s scripts/tests -p 'test_*.py'` |
| `ios_release_gate` | `xcodebuild build -project ios/Recap.xcodeproj -scheme Recap -configuration Release -destination 'generic/platform=iOS Simulator' -quiet` |
| `ios_archive_check` | `bash scripts/check-release-archive.sh` |
| Plans | `plans/<YYYY-MM-DD>-<slug>.md` |
| Scout reports | `scout/<YYYY-MM-DD>-<slug>/report.md` |
| Manual checks | `manual-check/<YYYY-MM-DD>-<slug>/check.md` |
| Taste canvas | `taste/<slug>/index.html` (committed; `source.*` git-ignored) |
| Security audits | `security-audit/run-<N>/` (git-ignored) |
| Reference docs | `plans/2026-12-19-meeting-recorder-on-phone.md`, `plans/2026-12-19-meeting-recorder-onedrive-upload.md`, `goals/2026-12-19-bob-recap-iphone-app/route.md`, `analytics/events.md`, `docs/device-spike.md` (route step 06), `docs/mac-onedrive-contract.md` (route step 12), `docs/release.md` (route step 15), `docs/audio-route-run.md` (headphone-change device run) |

**Every gate must pass before any handoff.** Run them in the order listed —
the fast ones fail first. Agents read the commands from this table; none of
them hardcodes one.

## Reviewers

One row per domain reviewer. `/buildidea` Phase 6.8 greps the changed-file list
against each regex and spawns every reviewer that matches; `/review --deep`
hands the diff to the first one. The regex is a floor — a reviewer is also
spawned on judgment when the diff touches its domain through other files.

| Agent | Fires when a changed path matches |
|---|---|
| `recap-app-reviewer` | `ios/Config/|\.entitlements$|Info[A-Za-z-]*\.plist$|\.xcconfig$|Keychain|Push|Notification|Background|BGTask|ExportOptions|testflight\.yml|ios\.yml` |
| `recap-integration-reviewer` | `\.xcodeproj/|project\.yml$|Package\.(swift|resolved)$|\.github/workflows/|^scripts/|Migration|Schema|Codable|UserDefaults|SwiftData|CoreData` |
| `recap-security-reviewer` | `Keychain|Auth|Login|Token|Secret|Credential|URLSession|WebSocket|OpenURL|onOpenURL|DeepLink|UniversalLink|WKWebView|\.entitlements$|Info[A-Za-z-]*\.plist$` |

## Architecture

**Targets** (`ios/Recap.xcodeproj`, hand-authored, no generator): `Recap` (application), `RecapWidgets` (app extension, embedded via "Embed Foundation Extensions"; widget bundle holds `RecordingLiveActivity`), `RecapTests` (unit tests, Swift Testing, hosted by the app). Each has a `PBXFileSystemSynchronizedRootGroup` (`ios/Recap/`, `ios/RecapWidgets/`, `ios/RecapTests/`). `ios/Config/` is a plain group in **no** target.

**Config chain:** `Config/Base.xcconfig` (project-level; the one place for `APP_DISPLAY_NAME`, `APP_BUNDLE_ID`, `APP_GROUP_ID`, `URL_SCHEME`, `ONEDRIVE_FOLDER_NAME`, PostHog key and host, deployment target, Swift settings) -> `Debug.xcconfig` / `Release.xcconfig` (the `Recap` target: its plist and entitlements twin) -> `Local.xcconfig` (git-ignored, `#include?` last line; holds the PostHog key and team id). Plists: `Info.plist` and `Info-Debug.plist` are identical twins, `Widgets-Info.plist` for the extension. Entitlements: Debug and Release twins plus `RecapWidgets.entitlements`, App Group only.

**Entry chain:** `RecapApp` (`ios/Recap/App/RecapApp.swift`) -> `MeetingListView` (list, `MeetingListModel`, zoom into `MeetingDetailView` with `PlayerModel`); `onOpenURL` -> `AppRouter.route(_:scheme:)` (pure; `bobrecap://record` opens the app to the list and never starts a recording; `bobrecap://meeting/<uuid>` opens a meeting; everything else `.ignored`), the last route kept in `AppRouter.State`.

**Analytics:** `ios/Recap/Support/Analytics.swift` is the one wrapper and the only file importing PostHog. Enabled only with a key, outside tests, and without `analytics.optOut`. Catalogue: `analytics/events.md`.

**Interruptions and rescue (2026-12-19, plan `04-interruptions-recovery`):** `InterruptionPolicy` (pure) decides every call, Siri, alarm or lost-headset event by one rule: resume on its own once per recording, then ask. An interruption closes the open chunk, stops capture, keeps the Live Activity up (`interrupted = true`, "Paused by a call — tap to resume", Resume beside Stop) and opens a gap; a lost input (`oldDeviceUnavailable`) restarts capture with no gap, and only a failed restart opens a `route_change` gap; an `AVAudioEngineConfigurationChange` is handled as the same lost input, and each restart writes an `audio-route` log line (the three suspected hiccups wait on `docs/audio-route-run.md` and are unfixed). Gap times are wall-clock seconds since `started_at` (`start_s`, `end_s`, `end_s >= start_s`), written to `session.json` as they close and into `meta.json`. At launch `RecoveryScanner` runs before the first start is accepted: every `InProgress/<id>/` with a readable chunk is stitched (an unreadable chunk dropped) into a meeting with `recovered = true` and a final `crash` gap from file dates; folders with nothing readable are deleted; a meeting already written is never duplicated.

**Outside-app start (2026-12-19, plan `05-outside-app`):** `StartRecordingIntent` (`AudioRecordingIntent`, `supportedModes = [.background, .foreground(.dynamic)]`), `OpenAndRecordIntent` (`.foreground(.immediate)`) and `TogglePauseIntent` (`LiveActivityIntent`) are compiled into both targets and reach the app through bridge coordinators (`RecordingStartCoordinator`, `RecordingPauseCoordinator`, like Stop and Resume) that `RecapApp` installs with `AppDependencyManager`. `LaunchPolicy.lockedStart` is `.openApp` until the device spike's `Locked start` row passes. The Control Center control is a `ControlWidgetToggle` (`RecordControl`, kind unchanged) whose value is `SharedState.isRecording(now:)` (12 h ceiling); its `RecordToggleIntent` starts by `LaunchPolicy.controlAction` and stops through `RecordingControlStopCoordinator` (`StopReason.control`); `RecordingStore` reloads the controls on every flag write. `IntentStartCoordinator` (app-only) decides, starts through `RecordingStore.start(source:)` and, when the microphone session is refused, shows the `needsTap` Live Activity phase ("Tap to start recording", a button running `OpenAndRecordIntent` with source `live_activity`, stale after 5 minutes) and counts `recording_failed` once. Every start carries a `RecordingSource` (`app_button | control | shortcut | widget | deep_link | live_activity`); the Record widget and the `needsTap` card are `Button(intent:)`s built by `StartButtons` (`widget`, `live_activity`); a link never starts a recording. `RecordLinks`, `AppRouter.source(for:)` and the `URLScheme` Info key are gone; `deep_link` stays for saved Shortcuts but is no longer sent. Siri phrases are English only.

**Design system and screen checks (2026-12-19, route step 07):** `ios/Recap/UI/Design/` holds tokens, type, colour (red only for recording; dark green `RecapColor.accent`, #1F6B45 / #2B8552 in Dark Mode, is the app's tint and the one colour for continue, resume and send; `RecapColor.stage` is the recording screen's dark green), glass (`RecordDock`: one glass capsule holding language and record, then language, Pause or Resume and Stop; its controls carry no glass of their own), motion (Reduce Motion aware) and haptics; `ios/Recap/UI/Components/` holds `RecordButton`, `Waveform` (+ pure `WaveformModel`), `DurationText`, `LanguagePill`, `StatusChip`. Screens are checked by `ios/RecapTests/Support/ScreenCheck.swift`, an in-house `ImageRenderer` harness (not swift-snapshot-testing) described in `docs/screen-checks.md`. A Debug gallery (`Debug/DesignGalleryView.swift`) is linked from the Diagnostics screen.

**Accessibility (2026-12-20, route steps 14 and 16, plans `14-a11y-polish` and `16-a11y-onto-main`):** `ios/Recap/UI/Accessibility/` holds the pure rules every screen asks: `MotionPolicy` (Reduce Motion: crossfade, no symbol effects, no waveform animation), `GlassPolicy` (Reduce Transparency: solid fill; Increase Contrast: glass with a border; `recapGlass` consults it and never stacks the two, so `RecordDock` follows it too), `ReflowPolicy` (stacked from `.accessibility1`; the meeting row lays its details in `FlowLayout`), `LevelDescription` (silent / quiet / speaking / loud, the waveform's one VoiceOver element "Sound level"), `MeetingRowAccessibility` (the row's spoken label and its Delete / Share actions), `StateAnnouncement` and `AccessibilitySnapshot` (the four properties `app_opened` carries beside `build_number`). Text colours that fail 4.5:1 are adaptive tokens in `Colors.swift` (`textSecondary`, `warningText`, `recordingText`, and `accentText`, the green for small text such as chip words and links; the fill `accent` carries white text), pinned by `ContrastTests` (the recording stage included). The recording screen's stage is dark in both schemes; its matrix render uses the system surface (see `docs/screen-checks.md`). Prominent buttons are tinted `RecapColor.accent` in `recapGlassButton(prominent:)`, and the fixture root carries the app tint. `AccessibilityMatrixTests` renders every screen in light and dark at `.large` and `.accessibility5`; the UI-test bundle `RecapUITests` (scheme `RecapAccessibility`, gate `ios_a11y_gate`) runs `performAccessibilityAudit` on each fixture screen, launched through the Debug-only seam `-recap-ui-fixture <screen>` / `-recap-color-scheme light|dark` (`Debug/UITestLaunch.swift`: in-memory meetings, no microphone, no Live Activity). `check-release-archive.py` refuses a Release binary that contains `UITestLaunch` or `UITestFixtureRoot`. Each fixture screen is audited in two looks (light at the default size, dark at `.accessibility5`) to keep the gate under about six minutes; the unit matrix covers all four. Ignored audit issues live in `RecapUITests/AuditAllowlist.swift`: at most three, system-owned elements only (today one: the system Siri tip card; the empty list draws its own scalable text rather than `ContentUnavailableView`). `Support/AccessibilityID.swift` is compiled into both `Recap` and `RecapUITests`. The audit runs on `iPhone 17` throughout (boot and destination), the person's decision: on this machine's `iPhone 16` simulator `performAccessibilityAudit` fails with "Invalid target app" for every app, Apple's Settings included. The audit leaves out `.contrast`, which samples pixels behind Liquid Glass and flips between runs; text contrast is pinned by `ContrastTests` instead.

**List row and dock clearance (2026-12-20):** The meeting row reflows with `ReflowPolicy` and lays its details in `FlowLayout` (chips wrap whole, times never break). The home record dock (the record button alone on glass, `RecordEntryView`) floats over the list and the meeting screen; both leave room for it with `RecordDockMetrics.listClearance`, sized from the record button's scaled diameter, and the meeting player (in a `SolidCard`) is pinned in a bottom `safeAreaInset` above that clearance. The recording screen's dock (Pause or Resume, Stop) is pinned in its own bottom `safeAreaInset`.

**OneDrive folder (2026-12-19, route step 11):** the person picks `bob-meetings` once through `UIDocumentPickerViewController` (`FolderPicker`); `FolderBookmark` keeps a security-scoped bookmark and a small `{display_name, saved_at}` file in Application Support (`FileBookmarkStore`, never UserDefaults), resolves it at launch and on every foreground, re-saves a stale one and marks an unreachable one lost (the bookmark is kept so a returning OneDrive app recovers). `HandoffPolicy` holds the two constants the device spike sets (`mainRoute`, `reportsUploadStatus`). No sign-in: the work tenant allows no app registration. `OneDriveFolderModel` is the only sender of the three `onedrive_folder_*` events.

**OneDrive hand-off (2026-12-19, route step 12, plan `12-onedrive-handoff`, source plan P2):** `HandoffCoordinator` (main actor, `@Observable`, built once in `RecapApp` and put in the environment) copies each stopped meeting into the chosen folder. `MeetingRevisionWritten` enqueues it from the revision's `DONE.json`; `MeetingDeleted` drops that folder's entries. Entries live in `handoff-queue.json` (`HandoffQueueStore`: tolerant decode, atomic write, a corrupt file set aside, unknown keys kept) and stay there, complete, until the meeting is deleted. `HandoffPlan` orders files (`audio.m4a`, `meta.json`, `DONE.json` last; a later revision copies only changed files, then `DONE.json`). Every destination is built by `ChosenFolderPath` alone (folder pattern, phone file names, symlinks resolved, path-component containment); `FolderTarget` copies each file to `.<name>.partial` and renames it inside one `NSFileCoordinator` write, never deletes, and balances security-scoped access with `finish()`. Kicks: `stop`, `launch`, `foreground`, `folderChosen` (`FolderBookmark.choose` posts `.oneDriveFolderChosen`), `presenter` (an `NSFilePresenter` on the folder) and `retryTimer`. `transient` and `quota` back off 30 s doubling to 30 min per entry; `noFolder`, `folderLost`, `unavailable` and `blockedByPolicy` set `pause` and keep everything queued. With `HandoffPolicy.mainRoute == .shareSheet` entries are queued and never drained. The Mac side is `docs/mac-onedrive-contract.md`.

### OneDrive hand-off (2026-12-19, P2)

No Microsoft sign-in: the work tenant allows no app registration. The route is the Files picker, then `FolderBookmark`; `HandoffCoordinator` drains `HandoffQueueStore` through `FolderTarget`, every path built by `ChosenFolderPath`, each file written as `.partial` then renamed, `DONE.json` last. `HandoffPolicy.mainRoute`, `reportsUploadStatus` and `shareFolderAsZip` are set by the device spike. What the person sees (route step 13): `HandoffStatus` is the chip on every meeting (saved on phone, handed to OneDrive, uploaded where the phone can tell, failed with tap to retry through `HandoffCoordinator.retry`), and `AttentionBanner` picks the one banner that matters (no folder, folder lost, unavailable, blocked, waiting for upload, quota). The fallback is Send to OneDrive: `MeetingShareItems` builds the items (folder, a `<folder>.zip` via `.forUploading` in `tmp/share/`, or the audio) from the local library copy only, and `ShareSheet` wraps `UIActivityViewController`, counting `meeting_shared_to_onedrive` on completion. The Mac side is `docs/mac-onedrive-contract.md`.

**Release (2026-12-19, route step 15, plan `15-testflight`):** a push to `main` touching `ios/**` is the release (`testflight.yml`); nothing uploads from a Mac. The team id is never in the repo: `ExportOptions.plist` has none and the workflow inserts `APPLE_TEAM_ID` into runner copies. Marketing version and build number live in `Base.xcconfig` only (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`; CI overrides the build with the run number) and reach the app and the widgets through `$(...)` references in all three plists. The icon is `Assets.xcassets/AppIcon.appiconset`, drawn by `scripts/make-app-icon.py`. Both targets carry a `PrivacyInfo.xcprivacy`; `scripts/check-release-config.py` keeps their required-reason categories in step with the sources. `scripts/check-release-archive.sh` archives unsigned and `check-release-archive.py` reads the result back; the same Python runs in CI on the signed archive. The PostHog key reaches CI builds as the `POSTHOG_PROJECT_KEY` secret (a command-line build setting in the Archive step, the run fails without it) and `check-release-archive.py` refuses a keyless app unless `--allow-missing-analytics-key`, which only the local `.sh` passes, when the Mac has no key. The one-time Apple setup is `docs/release.md`.

**Record flow:** `RecordFlowView` (overlay, one namespace) → `RecordEntryView` / `RecordingView`; display logic in `RecordingScreenModel` (route step 08).

**Debug-only diagnostics:** `ios/Recap/Debug/`, results in `docs/device-spike.md`, checked by `scripts/check-device-spike.py` (2026-12-19, route step 06).

**Planned modules by route step:** 02 meeting folders and `MeetingMeta`; 03 recorder and Live Activity; 04 interruptions and crash recovery; 05 intents, Control Center control, widget; 06 device spike; 07 design system; 08-10 screens; 11-13 OneDrive hand-off; 15 signing and TestFlight.

**SDK names confirmed (iPhoneSimulator27.3):** `WidgetBundleBuilder.buildBlock()` (empty bundle compiles), `onOpenURL`, `sensoryFeedback`, `symbolEffect`, `GlassButtonStyle`, `glassEffect`/`GlassEffectContainer`, `AudioRecordingIntent`, `ControlWidget*`, ActivityKit.

**Decisions (2026-12-19, plan `01-foundation`, source plan P1):** OneDrive, not iCloud; no Microsoft sign-in; the Mac transcribes, never the phone; the speech/microphone usage pair is kept for the keyboard's dictation key; Swift 6 with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (audio-thread code is marked `nonisolated`); `app_opened` is live, the other eight events stay planned; PostHog host is `eu.i.posthog.com`, code prepends `https://`.

**Traps:** CI refuses any `Double(` in `ios/` (use `Float`/`TimeInterval` values and `Duration`, not conversion calls); `analytics_check.py` scans `ios/RecapTests`, so `track("...")` literals there must be catalogued; `//` in an xcconfig is a comment; `Config/` must stay out of target membership or the plists are copied as resources.

## Conventions

The project's own non-negotiables. Each is enforced by a preflight check, a
verifier grep or a domain reviewer; a plan that breaks one is a plan that will
not pass. The planner reads these before writing, the implementer before
coding.

1. **No `Double` near money.** Amounts arrive as strings and go through one
   money module to `Decimal`. A `Double(` in the client is the same bug the
   web preflight greps for as `parseFloat`; the only sanctioned exception is
   chart geometry, in one named file. *(preflight BLOCK, verifier grep, CI)*
2. **Every reachable privacy gate is declared.** A camera, microphone,
   speech, photo or location API the app can reach has its
   `NS…UsageDescription` in **both** app Info.plists, with the same text.
   An undeclared gate does not deny — it terminates the process with no
   error. *(preflight BLOCK, guard script, CI)*
3. **No ATS exception in a shipping plist.** Cleartext localhost lives in the
   `-Debug` twin only. *(preflight BLOCK, CI)*
4. **Debug and Release entitlements match.** The one key allowed to differ
   is `aps-environment` (`development` / `production`), and it is optional:
   an app with no push carries it in neither file, which is consistent. Once
   either file claims it, both must, each with its own value. A capability
   added to one and not the other ships a Release build quietly missing it.
   *(preflight BLOCK, guard script, CI)*
5. **Persisted shapes decode tolerantly.** A new key on anything stored in
   UserDefaults, the keychain, a file or a shared container has a default on
   read; synthesized `Decodable` throws on a missing key even with a default.
   *(preflight WARN, app reviewer)*
6. **Background work is registered.** A new `BGTaskScheduler` identifier is in
   `BGTaskSchedulerPermittedIdentifiers`; a background mode is in
   `UIBackgroundModes`. *(preflight BLOCK)*
7. **Clock times print both digits.** `.minute(.twoDigits)`, never
   `.minute()` — "10:0" beside money is a wrong number. *(verifier grep, CI)*
8. **Never commit or push** unless explicitly asked. A run inside its card
   worktree commits to that card's own branch; that is asked for.
9. **A new file under `ios/Recap/` outside `Shared/` is added to the RecapWidgets exception list** in `project.pbxproj`, or it compiles into the widget (PostHog and other app-only imports then fail the build).


## What the tests cannot see

The suite is hermetic. Green proves nothing about these surfaces, which is why
the domain reviewers and the audit skill exist:

- **The distribution build.** Simulator tests run a Debug build with the
  Debug entitlements (and the development APNs entitlement, when the app
  declares push) and the Debug plist. Only the exported `.ipa`
  says which entitlements shipped — the TestFlight workflow reads them back
  from the archive for exactly this reason.
- **The device.** Push delivery, background refresh timing, the keyboard's
  dictation key, the home indicator, a real keychain group shared with an
  extension.
- **A privacy prompt.** The simulator surfaces a missing usage string as a
  crash with no message; nothing in a unit test opens the camera.
- **A file written by the previous build.** Tests decode fixtures the current
  code wrote; a user upgrades from last month's shape.
- **The extension boundary.** A widget reads the keychain through its own
  access group; a mismatch renders "sign in" beside a signed-in app with no
  error anywhere.


## Interview branches

`/buildidea` asks at most three questions from `.claude/skills/buildidea/templates/questions.md`.
Branches that the architecture above already settles should be answered from
this file rather than asked.
<!-- END DARK ARMY PACK -->
