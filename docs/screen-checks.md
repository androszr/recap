# Screen checks

Route step 07 (2026-12-19). How a screen is checked without anyone looking at a phone.

## The decision

The harness is in-house and built on SwiftUI's `ImageRenderer`, not on swift-snapshot-testing.

- No package: no new `Package.resolved` pin, no network in CI.
- Runs headless inside `xcodebuild test` on the simulator.
- No reference PNGs, so nothing drifts between Xcode point releases or simulator OS versions.

Cost accepted: it asserts properties, not pixels, so it cannot catch a subtle visual regression.
Liquid Glass may also render flat in `ImageRenderer`; every component therefore keeps a visible non-glass
layer (symbol, text, bars) so "not blank" stays meaningful.

## What it asserts

`ios/RecapTests/Support/ScreenCheck.swift`, `ScreenCheck.problems(name:width:maxHeight:view:)`, for light and dark
at the default size and at accessibility5 (width 393, the iPhone 16):

- an image is produced and has a size;
- at least 0.5 % of the pixels are visible (not blank);
- the rendered width never exceeds the proposed width (no horizontal overflow);
- the height stays under `maxHeight` when given;
- a meeting row (`MeetingRowLayoutTests`) is never taller than its parts stacked one per line, at the real 294 pt
  list-row width (a 402 pt iPhone 17 inset-grouped row with its chevron): a squeezed chip or a time broken mid-number
  is taller than the same piece rendered alone;
- the light and dark renders differ.

Each PNG is attached to the test result (`.xcresult`) for a human to look at. `ScreenCheckTests` proves the
harness catches a blank view, an overflow, an over-tall view and identical light and dark renders.

## What it cannot see

Whether glass, motion and haptics feel right, subtle spacing and colour, and platform-backed chrome
(`Menu`, `List`) that `ImageRenderer` may skip. The real `List` geometry and the floating record dock are covered
by `RecapUITests/ListLayoutTests` instead (no stretched row; the last row ends above the record button at the
default size and at accessibility5).

The recording screen is drawn on its dark green stage with a dark colour scheme in the app (`RecordingView`), but
its check renders `RecordingContent` on the system surface in light and dark, because the harness requires the two
renders to differ; the stage itself is seen only on a device.

`LanguagePill` is a `Menu`, which `ImageRenderer` draws as a placeholder that is the same in light and dark, so its face (`PillLabel`) is the view that is checked.

## Adding a check for a screen

Add a test to `ComponentScreenCheckTests` (or a new file) that calls `ScreenCheck.problems` on the view and
expects an empty list. Inject models and plain values; never a live `RecordingStore` or the microphone.
