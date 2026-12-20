# Analytics catalogue

- **App id:** `recap`
- **Wrapper:** `ios/Recap/Support/Analytics.swift` (the only file that imports PostHog)
- **Key source:** `PostHogProjectKey` Info key, from `POSTHOG_PROJECT_KEY` in the git-ignored `ios/Config/Local.xcconfig` on the Mac; TestFlight builds get it from the `POSTHOG_PROJECT_KEY` GitHub secret
- **Platform:** `ios`
- **Super-properties on every event:** `app`, `app_version`, `platform`, `build` (`debug` | `release`). No personal data, no titles or file names; string values over 64 characters are dropped.

| Event | When it fires | Properties | Question | Status |
|---|---|---|---|---|
| `app_opened` | Once per cold launch and on each return from background | `launch` (`cold` \| `warm`), `build_number` (int, `CFBundleVersion`: the CI run number on TestFlight builds), `text_size` (`default` \| `large` \| `accessibility`), `voiceover`, `reduce_motion`, `reduce_transparency` (bool) | How often is the app opened, cold versus warm, and which build is in use? | live |
| `screen_viewed` | A screen appears | `screen` (`list` \| `recording` \| `detail` \| `settings` \| `onboarding`) | Which screens are used? | live |
| `onboarding_completed` | Onboarding finishes | `mic_granted` (bool), `folder_chosen` (bool: a OneDrive folder is saved and not lost) | Do people grant the microphone? | live |
| `recording_started` | A recording begins | `source` (`app_button` \| `control` \| `shortcut` \| `widget` \| `deep_link` \| `live_activity`; `deep_link` no longer sent since 2026-12-20, a link never starts a recording), `language_hint` (`pl` \| `en` \| `mixed`), `locked` (bool), `folder_chosen` (bool: a OneDrive folder is saved and not lost) | Do people start meetings from outside the app more than from the app? | live |
| `record_link_opened` | A `bobrecap://record` link opens the app (it never starts a recording) | none | Does anything still open the bare record link? | live |
| `recording_stopped` | A recording ends | `duration_s` (int), `gap_count` (int), `size_mb` (int), `reason` (`user` \| `low_space` \| `live_activity` \| `intent` \| `control`) | Do long recordings finish cleanly? | live |
| `recording_failed` | A recording cannot start or continue | `reason` (`permission_denied` \| `session_activation` \| `no_space` \| `engine_error`), `source` | How often does recording fail, and why? | live |
| `recording_recovered` | A crashed recording is recovered on launch | `duration_s` (int) | How often does crash recovery save a meeting? | live |
| `recording_interrupted` | A gap in a recording closes (a call, Siri, an alarm or a lost headset) | `reason` (`interruption` \| `route_change`), `resumed` (`auto` \| `user` \| `live_activity` \| `stopped`), `gap_s` (int) | How often do calls interrupt a meeting, and is one automatic resume enough? | live |
| `meeting_shared` | The share sheet is opened for a meeting (the system gives no completion, so this counts opens) | `what` (`audio`), `source` (`list` \| `detail`) | What do people share? | live |
| `meeting_deleted` | A meeting is deleted | none | How many meetings are deleted? | live |
| `onedrive_folder_chosen` | A folder is saved from the picker | `source` (`onboarding` \| `settings` \| `banner`), `named_bob_meetings` (bool) | Do people choose the OneDrive folder, and is it the right one? | live |
| `onedrive_folder_lost` | The remembered folder can no longer be reached (once per transition) | `reason` (`unresolvable` \| `not_directory`) | How often does the phone break the remembered folder? | live |
| `onedrive_folder_refreshed` | A stale folder permission is re-saved | none | How often does the phone age the folder permission? | live |
| `meeting_handed_off` | A meeting's `DONE.json` is copied into the OneDrive folder | `revision` (int), `latency_s` (int, from Stop), `size_mb` (int), `attempts` (int) | Do stopped meetings reach OneDrive, and how fast? | live |
| `meeting_upload_confirmed` | The provider reports `DONE.json` uploaded (only where it reports status), once per meeting | `latency_s` (int, from hand-off) | Does OneDrive finish uploading what we hand over? | live |
| `handoff_failed` | A copy fails, or a pause reason first applies to a meeting | `reason` (`no_folder` \| `folder_lost` \| `unavailable` \| `blocked_by_policy` \| `quota` \| `transient`), `attempt` (int), `final` (bool) | How often does copying fail, and why? | live |
| `handoff_retried` | The app attempts again a meeting that failed before (`automatic`), or the person taps a failed chip or Try again (`user`) | `trigger` (`automatic` \| `user`) | How often does automatic retry rescue a hand-off, and how often must the person retry by hand? | live |
| `meeting_shared_to_onedrive` | The share sheet opened by Send to OneDrive is completed (the person picked a destination) | `what` (`folder` \| `zip` \| `audio`), `source` (`detail` \| `banner`) | How much does Send to OneDrive carry next to the automatic route? | live |
