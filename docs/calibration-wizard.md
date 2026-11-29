# Rekordbox offset-calibration wizard

This document is the functional specification for the native macOS calibration wizard. The UI is English even when development discussions are in French.

## Non-negotiable discovery rules

- Follow the workflow documented by `grufkork/rkbx_link`, the identified forks, and the selected Cheat Engine procedure.
- Never infer a new Rekordbox layout from an older version's roots or offsets. Older offsets may be tested only after the new live roots have been discovered and restart-validated.
- Initial scans and rescans use independently observed live values or addresses.
- A pointer scan writes the complete list to disk. The UI must never substitute a capped sample.
- The documented master-tempo scan uses Float values, maximum offset `4095`, maximum level `4`, and at most `16` different offsets per reverse-scan node.
- Pointer lists survive Rekordbox and application restarts. Rescans operate on the complete saved list.
- A path is accepted only after it resolves after Rekordbox restarts and its live value follows the corresponding control.
- TrackInfo and ANLZ discovery must not consume the archived 7.2.19 reference paths. Those references are diagnostics only.
- If the documented workflow or an explicitly approved adaptation cannot be reproduced, stop with a visible mismatch. Never silently fall back to a speculative layout.

## Interaction model

The wizard has eight screens. Only the current screen is visible. Back preserves every captured value and generated artifact.

From Step 1 onward, the window has two columns:

- Left: the current instructions, the next required human action, and a chronological substep timeline.
- Right: the persistent compact **Detailed test results** panel for Master BPM, Master Deck Index, and each deck's BPM, sample position, TrackInfo and ANLZ path.

Every long operation immediately shows a spinner beside the initiating control, disables conflicting controls, names the active operation near the top of the left column, and updates the current timeline row. Errors remain visible next to the failed row. The page automatically scrolls to the active row.

The application exposes one primary button only when a human boundary is reached. Pure computation is automatically chained. A Retry button appears only after an error. Typical human boundaries are:

- validate access;
- confirm that tracks or pitch values were changed;
- confirm that Rekordbox was fully restarted;
- confirm a live value seen in Rekordbox;
- continue to the next wizard screen.

## Step 1 — Identify the installed version

1. Detect the installed Rekordbox application and version.
2. Verify the signature prerequisite and read-only memory access.
3. If re-signing is required, use the original repository script through Terminal; do not reimplement its signing sequence.
4. Display the detected version and memory-access result.
5. Enable Continue only when the version is known and memory is readable.

## Step 2 — Identify live memory structures

1. Ask the user to load one distinct analyzed track on each deck and set distinct BPM values.
2. Capture the Master BPM and all four deck BPM values as Floats through one user action and one combined scan operation. Individual deck results remain visible, but no separate scan button is exposed for each deck.
3. Ask for changed pitch values and narrow the same address sets.
4. Play and pause each deck to prove that its associated sample position moves while playing and remains stable while paused.
5. Derive the common four-deck structure from the behaviorally retained deck addresses. Deck selectors are observations produced by this step, not imported from an older version.
6. Save complete pointer lists for Master BPM and the deck structure.
7. Identify the exact UInt8 Master Deck Index by selecting Decks 1, 2, 3 and 4 as Master in sequence, then save its complete pointer list before restarting Rekordbox.
8. During the same memory pass, independently inventory complete TrackInfo `Title:/Artist:/Album:` structures and readable, parsable ANLZ `.DAT` strings. These inventories do not validate their paths yet; they avoid another initial scan later.

## Step 3 — Confirm paths after restarting Rekordbox

1. Ask for a complete Rekordbox restart and new live BPM values.
2. Rescan the complete Master BPM and deck-structure pointer lists.
3. Re-read the four deck values and confirm the common deck root.
4. Rescan the complete Master Deck Index list during this same Rekordbox restart.
5. Independently re-inventory TrackInfo and ANLZ destinations and rescan any complete lists already created.
6. Repeat restart validation only while more than one plausible stable path remains.
7. Show live validation only when the currently selected path still requires a user comparison.

## Step 4 — Complete the numeric deck layout

1. Review the exact UInt8 Master Deck Index discovered in Step 2 with transitions Deck 1=`0`, Deck 2=`1`, Deck 3=`2`, Deck 4=`3`.
2. Confirm that its complete pointer list survived the shared Step 3 restart. Do not request another restart.
3. Display the validated Master BPM, four-deck structure and Master Deck Index paths in plain language.
4. Continue automatically to unresolved TrackInfo/ANLZ work; do not leave the user at a disabled Continue button.

## Step 5 — Discover and validate TrackInfo

TrackInfo discovery is independent of archived paths and starts from the deck objects validated in Steps 2–3. It does not perform a global reverse scan from every cached `Title:` string.

1. Dereference the confirmed common deck root and its four selectors `0`, `8`, `10`, and `18`.
2. Use the nearest supported version's TrackInfo offsets as an explicit hypothesis, never as automatic validation.
3. Run a local Structure-Spider comparison over the four deck objects. Test small common offset shifts in increasing distance from the reference layout.
4. At every candidate leaf, require four readable `Title:/Artist:/Album:` structures, four distinct addresses and four distinct values.
5. Stop at the first coherent four-deck layout; do not continue into an exhaustive global cache traversal.
6. Save exactly the four discovered paths and record the reference version and observed shifts.
7. Display the four titles read by the retained candidate paths and ask the user to confirm their Deck 1–4 association; do not require title entry.
8. Save those exact four selected paths without discarding the complete discovery list.
9. Ask the user to change all four tracks, then re-read exactly the same four paths. Display the second title set and reject the layout if any deck still returns its first title.
10. Reuse Step 3 restart evidence. The archived 7.2.19 result remains diagnostic only and is not consumed by discovery.

The UI timeline is: compare four deck structures → visually confirm the first displayed title set → change all four tracks → re-read the same paths → visually confirm the second displayed title set. A single readable title set can still be a Rekordbox cache object and must never complete Step 5.

## Step 6 — Discover and validate ANLZ

1. Independently scan every readable C string ending in `.DAT`.
2. Keep only paths whose files exist and parse as Rekordbox ANLZ data.
3. Record `.EXT` availability and phrase data when present; absence of `.EXT` is shown separately from an invalid `.DAT`.
4. Associate destinations with decks through behavior: when a deck's track changes, only that deck's ANLZ destination is expected to change.
5. Compare independently discovered before/after destination sets; never require a new track at the old address.
6. Reverse-follow references until a common four-deck structure or stable module-relative paths are discovered. Do not assume an old root or old selector values.
7. Save the complete path list and rescan it after restart. Reuse a Step 3 restart made after the list existed; request another restart only if ambiguity remains.
8. Accept only four distinct readable `.DAT` paths whose files parse. Validate beat-grid data; validate phrase data from `.EXT` when available.

The UI timeline is: DAT/EXT inventory → behavioral association → complete pointer search → restart rescan (if needed) → four-deck parse review. Only required track changes and an optional restart are buttons.

## Step 7 — Confirm every OSC input

Display all 17 required results continuously. Refresh them from live memory, let the user manipulate Rekordbox, and require explicit confirmation of every plausible field. A historical/reference agreement is diagnostic and never confirms a field automatically.

## Step 8 — Generate offsets-macos

Generate only when all 17 required fields have discovery evidence and live validation. Show the exact entry and provide two distinct actions:

- **Install in Rkbx Link**: create a timestamped backup, append the version to the active `data/offsets-macos` file used by the running application, then refresh version support.
- **Export a Copy**: write a complete file to a user-selected location without activating it.

Never present an exported copy as an installed/supported version.

## Persistence and recovery

- Persist the current wizard step, entered values, complete pointer-list paths, rescan counters, selected paths, validation evidence, and generated output.
- On launch, rebuild readiness from durable artifacts; do not require process-local booleans from a prior run.
- A missing or unreadable artifact marks only its dependent substep incomplete.
- Back never deletes evidence. Explicit Restart Discovery actions explain exactly which artifacts they clear.
- A failed rescan is not counted.

## Source basis and approved adaptations

- Upstream methodology: `grufkork/rkbx_link` and the identified Rekordbox Link forks.
- Master-tempo settings and workflow: `2ndwest/putzbox_link` captures and Cheat Engine pointer-scanner/rescan workflow.
- Approved application adaptations: native Rust memory reader, persistent complete pointer-list files, live SwiftUI status, TrackInfo search anchored to behaviorally validated deck objects, and ANLZ behavioral association. These adaptations preserve the upstream narrowing and restart-validation semantics; they do not infer new layouts from old offsets.
