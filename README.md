<p align="center">
  <img src="docs/images/app-icon.png" width="128" height="128" alt="Bob Recap app icon">
</p>

<h1 align="center">Bob Recap</h1>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-26%2B-black" alt="iOS 26+">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <img src="https://img.shields.io/badge/UI-Liquid%20Glass-1f6f4a" alt="Liquid Glass">
  <img src="https://img.shields.io/badge/ships%20via-TestFlight-blue" alt="TestFlight">
</p>

**One tap records the meeting. OneDrive carries it to the Mac.** Bob Recap is
an iPhone app for people who sit in a lot of meetings, mostly in Polish, and
want every one of them captured without fiddling with the phone. Press record
on the Lock Screen, in Control Center, with the Action button or by asking
Siri. Put the phone down. When you press Stop, the meeting goes to your
`bob-meetings` folder in OneDrive, and your Mac transcribes it.

<p align="center">
  <img src="docs/images/list-light.png" width="200" alt="The meeting list: meetings grouped by day, each with its title, start time and length, a language pill and status chips such as Recovered and Saved on phone, with the red record button floating at the bottom.">
  &nbsp;
  <img src="docs/images/recording.png" width="200" alt="The recording screen: a dark green stage with a running 12:05 timer, a live sound line, a reminder to tell people you are recording, and one glass dock with the language pill, Pause and Stop.">
  &nbsp;
  <img src="docs/images/detail-light.png" width="200" alt="A meeting's screen: its title, date and length, Recorded and Saved on phone chips, a note that the Mac will transcribe it once OneDrive has it, a green Send to OneDrive button and a glass player.">
  &nbsp;
  <img src="docs/images/onboarding-1.png" width="200" alt="The first page of the welcome: Record every meeting with one tap, with three plain lines on where the audio goes and a reminder to tell people before you start.">
</p>

## Why Bob Recap

**The meeting starts. Your phone is in your pocket.** Meeting recorders ask you
to unlock the phone, find the app, pick a template and sign in. By then the
first five minutes are gone. Bob Recap is built around four promises:

- **One tap, from anywhere.** Start from the Lock Screen, Control Center, the
  Action button, a Home Screen widget, a Siri phrase or the big red button in
  the app. Pause and Stop sit in the Dynamic Island and on the Lock Screen.
- **Nothing is lost.** Audio is written in short chunks as it records. A phone
  call pauses the recording, resumes once on its own, and then waits for you
  with a Resume button. If the app crashes, the next launch rescues the
  recording and marks the gap.
- **Never invisible.** A Live Activity is always on screen while the
  microphone is on. If iOS will not show one, the app does not record.
- **No accounts.** No Microsoft sign-in and no servers of its own. The phone
  hands each meeting to the OneDrive app you already use, and the Mac does the
  transcribing.

<p align="center">
  <img src="docs/images/interrupted.png" width="250" alt="After a phone call: Paused by a call. Press Resume when you're back in the meeting. The timer is held at 12:05, with the line Nothing is lost — everything so far is saved, and a green Resume button.">
  &nbsp;
  <img src="docs/images/onboarding-3.png" width="250" alt="The OneDrive page of the welcome: Keep your meetings in OneDrive, with three numbered steps for choosing the bob-meetings folder, a Choose folder button and Later — meetings wait on this iPhone.">
  &nbsp;
  <img src="docs/images/detail-dark.png" width="250" alt="The same meeting screen in Dark Mode.">
</p>

## How a meeting travels

```
 iPhone                          OneDrive                      Mac
 ──────                          ────────                      ───
 tap Record ─► audio in chunks
 tap Stop   ─► meeting folder ─► bob-meetings/<time>_<id>/ ─► check DONE.json
               audio.m4a            audio.m4a                   transcribe (Whisper)
               meta.json            meta.json                   notes and tasks
               DONE.json (last)     DONE.json
```

1. **Record.** The recorder writes AAC audio at 48 kHz mono in chunks, so a
   crash costs seconds, not the meeting. A language pill (PL, EN or mixed)
   tells the Mac what to listen for.
2. **Stop.** The chunks are stitched into one meeting folder: `audio.m4a`
   first, `meta.json` second, and `DONE.json` last. `DONE.json` holds a
   checksum for every file, so a half-copied folder can never look finished.
3. **Hand off.** The folder is copied into `bob-meetings`, which you chose once
   in the OneDrive app's folder picker. A queue retries when OneDrive is
   offline. Each meeting shows where it is: *Saved on phone*, *Handed to
   OneDrive*, *Uploaded*, or *Failed — tap to retry*.
4. **Backup route.** *Send to OneDrive* on any meeting shares it as a zip, or
   as audio only, through the share sheet.
5. **Transcribe.** The Mac reads the folder once `DONE.json` checks out. The
   whole contract is in [docs/mac-onedrive-contract.md](docs/mac-onedrive-contract.md),
   with a checker at `scripts/verify-meeting-folder.py`.

## The look

Bob Recap is a native SwiftUI app on iOS 26 **Liquid Glass**: a dark green
recording stage, one glass dock (language, Pause or Resume, Stop), a hero
record button that morphs into the recording screen, a live sound line, a
monospaced timer, haptics on every state change, and SF Symbols with symbol
effects. It is one-handed: the controls you need live at the bottom.

It is built to be used by everyone:

- **Dark Mode** everywhere, with text colours checked against a 4.5:1
  contrast bar.
- **Dynamic Type** up to the largest accessibility sizes. Screens restack
  instead of truncating.
- **VoiceOver** names for every control, and the sound line reads aloud as
  *silent*, *quiet*, *speaking* or *loud*.
- **Reduce Motion** swaps morphs for crossfades. **Reduce Transparency** turns
  glass into solid cards.

Every screen is rendered in light and dark, at default size and at the
largest text, inside the test suite. An `XCUITest` accessibility audit then
runs over each screen.

<p align="center">
  <img src="docs/images/settings.png" width="250" alt="Settings: default meeting language Polish, a switch for anonymous usage counts (counts only, never audio, titles or names), the version, and Show first-run again.">
</p>

## Quick start

You need a Mac with **Xcode 27.3** and the iOS 26 simulator.

```bash
git clone https://github.com/androszr/recap.git && cd recap
open ios/Recap.xcodeproj
```

Pick the **Recap** scheme and an iPhone simulator, then press Run. **You'll
see:** the welcome pages (microphone, then the OneDrive folder), then the meeting list with the red record button
at the bottom. The simulator records from your Mac's microphone.

To try a screen without recording anything, launch it on sample data:

```bash
xcrun simctl launch booted com.robertandrosz.recap -recap-ui-fixture recording -recap-color-scheme dark
```

The screens are `list`, `empty`, `record`, `recording`, `recording-interrupted`,
`detail`, `settings`, `banner` and `onboarding-1` to `onboarding-4`. This seam
exists only in Debug builds, and the release archive check refuses a build
that contains it.

**Your own settings** go in `ios/Config/Local.xcconfig`, which is git-ignored:

```
DEVELOPMENT_TEAM = <your 10-character team id>   // for a cable build to a phone
POSTHOG_PROJECT_KEY = <public project key>       // optional; empty sends nothing
```

The app's name and bundle id are one setting each, in `ios/Config/Base.xcconfig`.

## Checks

Every change passes these, fastest first. The exact commands are in the
**Identity** table of [docs/context.md](docs/context.md).

| Check | What it proves |
|---|---|
| Build | The app and widget extension compile for the simulator |
| Tests | 400+ Swift Testing cases on the simulator: recorder, interruptions, rescue, meeting folders, hand-off queue, screens in light, dark and the largest text |
| Accessibility | `XCUITest` `performAccessibilityAudit` on every screen (scheme `RecapAccessibility`, iPhone 17 simulator) |
| Entitlements | Debug and Release entitlements agree, and the App Group matches the bundle id |
| Privacy | Every permission the app asks for has its usage text, in every Info.plist |
| Release config | Signing, export options and the upload workflow fit together |
| Guard tests | The Python guards above have their own tests |
| Release build and archive | A Release build compiles. An unsigned archive is read back for test-only code, entitlements and privacy manifests |

## Ship it to TestFlight

A push to `main` that touches `ios/` is the release.
[`.github/workflows/testflight.yml`](.github/workflows/testflight.yml) archives,
signs, exports and uploads the build, and its run summary names the build
number. The one-time Apple setup is in [docs/release.md](docs/release.md):
identifiers, the App Group, the app record, an App Store Connect API key, and
six GitHub secrets.

After the first install, [docs/device-spike.md](docs/device-spike.md) is the
on-phone checklist. It covers a locked-phone start, audio quality, and whether
the OneDrive app appears in the folder picker on a managed work phone.

## Privacy in brief

- The audio stays on the phone until it is handed to **your** OneDrive. Bob
  Recap has no server of its own.
- No Microsoft sign-in: no MSAL, no Graph, no app registration. The OneDrive
  app does the uploading.
- No transcription on the phone. The Mac does it.
- The microphone is never on without a Live Activity showing.
- Usage counts are anonymous and can be switched off in Settings. They never
  carry audio, titles, names or file names. Every event is listed in
  [analytics/events.md](analytics/events.md).

## Project layout

```
ios/Recap/            the app
  Recording/          recorder, chunks, interruptions, rescue
  Storage/            meeting folders, library, DONE.json
  OneDrive/           folder bookmark, hand-off queue, status
  Intents/            App Intents, Siri phrases, Control Center, Action button
  UI/                 screens, design system, accessibility rules
  Debug/              diagnostics, design gallery, sample-data screens (Debug only)
ios/RecapWidgets/     Live Activity, Control Center control, Home Screen widget
ios/RecapTests/       unit and screen tests
ios/RecapUITests/     accessibility audit
scripts/              guards, release checks, meeting-folder checker
docs/                 context, release, device spike, Mac contract, screen checks
analytics/            the anonymous event catalogue
```

## How it was built

Bob Recap was built in two days as one goal on
[Dark Army](https://github.com/androszr/dark-army)'s board. A pilot planned
the route in 16 small steps, from the foundation through the recorder,
start-from-anywhere, the design system and each screen, then OneDrive,
accessibility and TestFlight. Each step was built by a coding agent, checked
by a blind verifier that never saw the builder's report, scanned for bugs and
reviewed before it merged. The goal's charter, plans and hand-checks stay on
the build machine (they are git-ignored). What each step left behind for the
next one is summarised in [docs/context.md](docs/context.md).

## Why I built it

Most of my meetings are in Polish, and most of what matters in them is lost by
the time I write it down. I wanted a recorder I could start without looking,
that never loses an hour to a phone call, and that hands everything to the Mac
for the slow part. It is vibe coded, a side project, and a work in progress.

## Credits

Built with [Claude Code](https://claude.com/claude-code). Anonymous counts use
[PostHog](https://posthog.com) (posthog-ios, pinned). Copyright (c) 2026
Robert Androsz.
