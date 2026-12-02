# RKBX Link UI

Native macOS interface and calibration assistant for exporting live Rekordbox deck data to OSC and Ableton Link.

RKBX Link UI adds a SwiftUI desktop application to the Rust engine from
[`grufkork/rkbx_link`](https://github.com/grufkork/rkbx_link). It provides a guided workflow for detecting compatible Rekordbox memory offsets, managing network destinations, viewing logs, and reviewing the OSC values being transmitted.

> [!IMPORTANT]
> RKBX Link UI is an independent community project. It is not affiliated with,
> endorsed by, or supported by AlphaTheta Corporation, Pioneer DJ, or the
> Rekordbox product team. Rekordbox is a trademark of its respective owner.

## Features

- Native SwiftUI application for macOS 13 or later
- Start and stop controls for the Rust engine
- Live application log and OSC message table
- OSC source interface and multiple destination configuration
- Ableton Link support inherited from the upstream engine
- Automatic Rekordbox version detection
- Guided memory-offset calibration assistant
- Persistent calibration state and restart validation
- Generation and installation of validated `offsets-macos` entries
- Read-only Rekordbox memory scanner

## Current scope

The native application and calibration workflow target Apple Silicon Macs. A
supported Rekordbox version must have a validated entry in
[`data/offsets-macos`](data/offsets-macos) before the engine can read it.

Memory access requires adding the `get-task-allow` entitlement to the local
Rekordbox application. This removes its original notarized signature. The UI
uses the original re-signing procedure supplied with the project and explains
when Rekordbox must be closed.

> [!WARNING]
> Re-signing modifies the local Rekordbox application bundle. Rekordbox updates
> may restore the original signature, requiring the procedure to be repeated.
> Make sure you understand and accept this local modification before continuing.

## Build the macOS application

Requirements:

- macOS 13 or later on Apple Silicon
- Xcode command-line tools
- A current stable Rust toolchain
- Swift 5.9 or later

```sh
git clone https://github.com/DavidROnyx/rkbx-link-ui.git
cd rkbx-link-ui
chmod +x macos/build-app.sh
./macos/build-app.sh
open "dist/RKBX Link UI.app"
```

The build script compiles the Rust engine and SwiftUI frontend, embeds the
runtime files, and creates an ad-hoc-signed application bundle.

For Swift Package Manager development, the application locates the repository
automatically. Set `RKBX_LINK_UI_HOME` to override the project directory. The
legacy `RKBX_LINK_HOME` variable remains supported for compatibility.

## Configuration

Configuration is stored in the plain-text [`config`](config) file. The native
home screen can edit and save the common OSC network settings:

- local source interface and port;
- one or more OSC destination addresses and ports;
- detected Rekordbox version.

The default OSC source port is `4450`; the default destination port is `4460`.
The Settings view exposes the remaining engine options.

When `app.auto_update` is enabled, macOS checks the repository's
`version_macos` marker and the public `data/offsets-macos` file. The historical
Windows updater continues to use `version_exe` and its licensed offset source;
the two platform update paths are kept separate.

## Calibration methodology

Offset discovery follows the documented upstream and Cheat Engine workflow. It
does not infer a new Rekordbox layout from an older version. Pointer lists are
saved in full, retained between Rekordbox restarts, rescanned until stable, and
validated against live values before an offset entry can be written.

The complete workflow and its evidence requirements are documented in
[`docs/calibration-wizard.md`](docs/calibration-wizard.md).

## Privacy and network behavior

The memory scanner reads the local Rekordbox process and does not write to its
memory. OSC and Ableton Link traffic is sent only to the interfaces and
destinations configured by the user. Review the `config` file before enabling
network output.

## Support and contributions

This is a personal, AI-assisted project maintained by someone who is not a
professional software developer. Bug reports with reproducible details are
welcome, but support, response times, and fixes are not guaranteed.

Unsolicited pull requests are not expected and may be closed without review.
Please read [`CONTRIBUTING.md`](CONTRIBUTING.md) and open an issue before doing
implementation work if you want to propose a change.

Security-sensitive reports should follow [`SECURITY.md`](SECURITY.md).

## Origin and license

RKBX Link UI is a modified work based on
[`grufkork/rkbx_link`](https://github.com/grufkork/rkbx_link), with additional
work informed by its community forks. The Git history and
[`NOTICE.md`](NOTICE.md) preserve that origin and the relevant attribution.

The project is distributed under the GNU General Public License version 3.
See [`LICENSE`](LICENSE). There is no warranty.
