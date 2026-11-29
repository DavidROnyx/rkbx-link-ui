# Project development rules

## Rekordbox offset discovery

Follow the documented procedure and methodology used by the upstream
`grufkork/rkbx_link` project and its identified forks. When those projects
explicitly rely on Cheat Engine, reproduce Cheat Engine's documented workflow
faithfully.

- Do not invent a replacement offset-discovery method or infer a new-version
  layout from offsets belonging to an older Rekordbox version.
- Start from the value type and narrowing sequence documented by the projects
  (for example: float BPM scan, value changes, and deck/master changes).
- A pointer scan must save the complete pointer list to disk. Do not substitute
  a capped or arbitrarily ordered sample of paths.
- Match the rescan mode documented by the selected upstream workflow. The
  `2ndwest/putzbox_link` Rekordbox procedure uses Cheat Engine `Value to find`
  with type `Float` and the current master tempo; Cheat Engine also supports
  rescanning by a newly found exact address in its general documentation.
- Preserve pointer lists between restarts and allow repeated rescans until
  stable paths remain.
- Prefer the documented short paths with relatively small offsets only after
  they have survived the required rescans.
- Validate the resulting paths against the live Rekordbox values before writing
  an `offsets-macos` entry.
- Keep observations, documented facts, and proposed adaptations distinct. Cite
  the upstream repository, fork, issue, or Cheat Engine documentation used for
  each workflow change.
- If the documented method cannot be reproduced, stop and report the mismatch;
  do not silently introduce a speculative algorithm.

Any deviation or adaptation must be explained to and approved by the user
before it is implemented.

For the documented `putzbox_link` master-tempo scan, reproduce the captured
settings: maximum offset value `4095`, maximum level `4`, and maximum `16`
different offsets per node. Save the complete pointer list before restarting
Rekordbox; do not replace it with an in-memory or UI-limited sample.

## Canonical calibration stages

Use these exact stage numbers in the application, documentation, logs, and
future discussions:

1. Detect the installed Rekordbox version.
2. Discover the Master BPM and the BPM values for the individual decks. For
   each deck structure, play and pause the track to correlate and confirm the
   associated sample-position field before accepting the structure.
3. Restart Rekordbox and confirm that the discovered pointer paths remain
   valid after restart.
4. Apply the internal offsets from the latest known version to the newly
   identified roots.
5. Ask the user to confirm every required value: BPM, sample positions,
   Master deck index, TrackInfo, and ANLZ/DAT/EXT paths and contents.
6. Generate the corresponding `offsets-macos` entry.
7. If any field fails or the user does not validate it, stop without
   generating or modifying `offsets-macos`.
