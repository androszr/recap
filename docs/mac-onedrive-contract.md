# Mac hand-off contract: reading meetings from OneDrive

The phone (Bob Recap) copies every stopped meeting into one OneDrive folder, `bob-meetings`, through the OneDrive app. The Mac loop reads that folder. This file is the whole contract between the two; the layout is one-way, so a change here is a change to both apps. Written 2026-12-19 (route step 12, plan `12-onedrive-handoff`, source plan `plans/2026-12-19-meeting-recorder-onedrive-upload.md`).

## Where the folders are

- In OneDrive: `bob-meetings/`, in the person's work OneDrive.
- On the Mac, once the OneDrive sync client is signed in: `~/Library/CloudStorage/OneDrive-<organisation>/bob-meetings/`. The organisation part differs per tenant.
- Configure the path in the Mac app; never guess or search for it.
- Accept only folder names matching `^\d{4}-\d{2}-\d{2}T\d{2}-\d{2}-\d{2}Z_[0-9a-f]{8}$`, and apply the same rule to the base name of a `.zip`. Ignore anything else in `bob-meetings`.
- Each meeting is one sub-folder, `<ISO-time>_<short-uuid>/`, for example `2026-12-19T09-05-03Z_abcdef12/`. The time is UTC start of the recording, so folders sort by start; the 8 hex characters keep two meetings in the same second apart.

## Folder layout

- `audio.m4a` is the only source of content: AAC mono 48 kHz, 64 kbps (or the device spike's pick).
- `meta.json` follows schema 1 and includes `language_hint` (`pl`, `en` or `mixed`) and `gaps` (stretches with no sound: calls, lost headsets, crashes).
- `DONE.json` lists every other file as `{name, size, sha256}` and carries `revision`. It is written last.
- A `<folder>.zip` produced by the app's Send to OneDrive backup is unpacked into a folder of the same name, then treated like any other.
- An audio-only share (a bare `.m4a` with no `DONE.json`) is treated as audio with hint `pl`.
- When unpacking a `.zip`, refuse absolute paths, `..` components, symlinks and any entry whose name is not in the phone file list (`audio.m4a`, `meta.json`, `DONE.json`).
- A later `revision` of the same folder rewrites only the files whose hash changed (in practice `meta.json`) and then `DONE.json` again, so re-check the folder whenever `DONE.json` changes.
- The phone may hold a file as `.<name>.partial` while it copies. Ignore every `.partial`.

## When a folder is complete

- `DONE.json` is present, and every file it lists exists and matches its size and SHA-256. Check with `scripts/verify-meeting-folder.py <folder>`.
- The hashes in `DONE.json` prove the files are intact, not who wrote them. Anyone who can write to the OneDrive folder can write a matching `DONE.json`.
- Files arrive in any order, so verify and never trust arrival order or presence alone.
- A folder with no `DONE.json`, a `.partial` file or a mismatching hash is not complete: wait and look again, never process it.

## Files On-Demand placeholders

- OneDrive may show a file as a placeholder that is not on disk. Set "Always Keep on This Device" for `bob-meetings`, or read each file fully (which downloads it) and then re-verify.
- A `launchd` job reading the folder may need Full Disk Access to see `~/Library/CloudStorage`.

## Transcription on the Mac

- Whisper large-v3 or large-v3-turbo through whisper.cpp with Core ML or Metal, or MLX Whisper. Both handle Polish well.
- Pass `language_hint` as the language when it is `pl` or `en`. For `mixed`, detect the language per segment.
- `gaps` mark interruptions: do not treat the silence there as the end of the meeting.
- Then produce notes and tasks from the transcript.

## What the Mac may write

- Never edit or delete a file or folder the phone wrote.
- Outputs (transcript, notes, tasks) go to `bob-meetings/Outbox/<folder>/`, built only from a folder name that passed the check under "Folder layout", never from a name taken from inside a file.
- `PROCESSED.json` goes in the meeting folder: `{schema: 1, revision_processed, processed_at, model, outputs}`. It tells the phone (and the next Mac run) which revision was handled.
- The phone ignores `Outbox/` and `PROCESSED.json`, and never deletes anything in `bob-meetings`.
