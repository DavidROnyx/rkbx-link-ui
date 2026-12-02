# macOS Setup for RKBX Link UI

## Configuration

You'll need to update the config to look for Rekordbox 7.2.8. The default config is for Windows.

## Re-signing Rekordbox

macOS prevents reading memory from other processes, even with `sudo`. This is due to:
1. System Integrity Protection (SIP)
2. Rekordbox being notarized by Apple
3. Rekordbox lacking the `get-task-allow` entitlement

Instead of disabling SIP, we re-sign Rekordbox ourselves to add the `get-task-allow` entitlement.
Use the `resign_rekordbox.sh` script to remove the signature, update the entitlements, and re-sign.

What This Does
- ✅ Removes Apple's notarization (allows library injection if needed)
- ✅ Adds `get-task-allow` entitlement (allows memory reading)
- ✅ Keeps all Rekordbox's original entitlements (audio, camera, etc.)
- ⚠️  Rekordbox will show security warning on first launch (right-click → Open to bypass)

After re-signing:
- `task_for_pid()` succeeds
- Memory reading works with `sudo ./rkbx-link-ui`
- All SIP protections remain active

This is a one-time command and will persist after reboots.

## Scanning Offsets

### Read-only Float verification

The macOS backend can enumerate readable virtual-memory regions and perform a
bounded, read-only search for aligned `f32` values. Rekordbox detection is
available without opening the UI:

```sh
target/debug/rkbx-link-ui --probe-rekordbox
```

An explicit development-only float scan can be launched with:

```sh
target/debug/rkbx-link-ui --scan-f32 128.0 0.01 1000
```

The arguments are the target value, tolerance and maximum number of results.
This command never writes to Rekordbox memory. The native assistant uses this
same Rust primitive as the first narrowing stage before its on-disk pointer scan.

### In-application pointer workflow

The native Memory Offset Assistant and Rust engine reproduce the master-tempo procedure
documented by `2ndwest/putzbox_link` and Cheat Engine. Cheat Engine itself is
not required:

1. Search the displayed master tempo as a `Float` from the native assistant.
2. Change the master tempo or master deck and repeatedly narrow the same scan.
3. Run the Rust pointer scan with maximum offset `4095`, maximum level `4`, and
   maximum `16` different offsets per node.
4. Save the complete pointer list to disk before restarting Rekordbox.
5. After each restart, rescan the complete file by current master-tempo `Float`
   value. Each filtered generation is written to a new file.
6. Prefer short paths with small offsets only after they survive those rescans.
7. Validate the selected module-relative path against the live Rekordbox value.

The engine writes to a `.partial` file and atomically publishes the pointer list
only after its `COMPLETE` record. The assistant persists the BPM values,
pointer-list path, rescan count and selected stable path. It deliberately does
not create an `offsets-macos` entry
until the remaining OSC fields have their own documented discovery evidence and
live validation. No offsets from older Rekordbox versions are used as layout
evidence for a newer version.

Sources:

- `https://github.com/2ndwest/putzbox_link#updating`
- `https://www.cheatengine.org/help/pointer-scan.htm`

## Supporting Programs

### resign_rekordbox.sh

Removes Apple notarized signature and re-signs with our own.
Used to add the allow-get-task entitlement so we can read Rekordbox memory.
