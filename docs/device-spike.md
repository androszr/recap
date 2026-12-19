# Device spike — results

Route step 06. The Debug build's Diagnostics screen (button on the main screen, test builds only)
lets one run on the work iPhone settle the questions below. Until a row is filled in, the safe
default stays in the code. `python3 scripts/check-device-spike.py` keeps this page and the constants honest.

## Procedure

1. Install the Debug build on the work iPhone with the OneDrive app signed in. Create `bob-meetings` in the OneDrive app if it is missing.
2. Open Diagnostics. Audio check: record 64 kbps and 96 kbps, play both, note which is clear enough.
3. Choose folder: note whether OneDrive shows under Locations; open OneDrive, then `bob-meetings`, press Open.
4. Force-quit and reopen, press Resolve. Restart the phone, press Resolve again. The folder name must show both times.
5. Press Arm, lock the phone, start Record from the Control Center control, wait 30 seconds, press Stop on the Lock Screen card.
6. Unlock and open Diagnostics: the log shows the 50 MB write, then the upload status every 10 seconds.
7. On the Mac, time how long until the `_spike` folder shows in `bob-meetings`.
8. Press Share test, choose OneDrive, then `bob-meetings`, then Upload.
9. Press Clean up; the `_spike` folder disappears.
10. Fill the table (`PASS`, `FAIL`, the bit rate, or the minutes), then change the constants it names.

## Results

| Row | Result | Sets |
|---|---|---|
| Locked start (AudioRecordingIntent from Control Center, phone locked) | PENDING | `LaunchPolicy.lockedStart`: `PASS` makes it `.background`, otherwise `.openApp` (default) |
| Audio quality (AAC mono 48 kHz, 64 vs 96 kbps; pick) | PENDING | `AudioFormat.current` bit rate: `64 kbps` or `96 kbps` (default 64 000) |
| Picker shows OneDrive (work account, OneDrive app signed in) | PENDING | `HandoffPolicy.mainRoute`: any `FAIL` in rows 3 to 6 gives `.shareSheet`, else `.folder` (default) |
| Picker reaches OneDrive ▸ bob-meetings | PENDING | `HandoffPolicy.mainRoute`, as the row above |
| Bookmark survives relaunch and reboot | PENDING | `HandoffPolicy.mainRoute`, as above |
| 50 MB write after locked recording stops | PENDING | `HandoffPolicy.mainRoute`, as above |
| Minutes until the folder is on the Mac | PENDING | No constant; informs `docs/mac-onedrive-contract.md` (step 12) and the "waiting over an hour" banner (step 13) |
| Provider reports upload status | PENDING | `FolderTarget.reportsUploadStatus`: `true` only on `PASS` (default `false`) |
| Share sheet reaches OneDrive ▸ bob-meetings | PENDING | No constant; decides whether Send to OneDrive (step 13) is a viable backup and whether `MeetingShareItems` sends the folder or its zip |
