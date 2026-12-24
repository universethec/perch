<p align="center"><img src="assets/icon.png" width="84" alt="Perch icon"></p>

<h1 align="center">Perch</h1>
<p align="center">Move to the top of your Mac. Press a number. Switch VS Code windows.</p>

<p align="center"><a href="https://github.com/universethec/perch/releases/download/v0.1.0/Perch-0.1.0-arm64.zip"><strong>Download for Apple silicon</strong></a> · <a href="https://github.com/universethec/perch/releases/tag/v0.1.0">Release notes</a> · <a href="LICENSE">Free for personal use</a></p>

**Early preview · macOS 14+ · Apple silicon download.** This build lists VS Code windows and requests focus by number or click. The amber signal and agent activity in the animation are a **simulation**. This release has no agent integration.

![Simulated workflow. A quiet light appears. The panel opens, Studio is waiting, and pressing 2 brings its window forward.](assets/perch.gif)

## Try it

1. Download the ZIP, extract it, and move Perch to Applications. The download is ad hoc signed and has not been notarized by Apple. macOS may block it. You can also build from the source below.
2. Launch Perch. It lives in the menu bar. To use the switcher, give Perch Accessibility access in System Settings → Privacy & Security → Accessibility. This is a powerful permission. Only enable it for a copy you trust.
3. Open a few windows in Visual Studio Code. Rest the pointer at the top center of the display or click the Perch menu bar icon. Wait for the list before typing a number.
4. Right-click the Perch menu bar icon to try the sample activity panel, disable hover, open Accessibility settings or quit. Demo selections close the panel without switching windows.

| Control | Action |
| --- | --- |
| 1 through 9 | Select a window on the current page |
| Left and right arrows | Change pages when more than nine windows are open |
| Click a row | Select that window |
| Escape | Close the panel |

The list is a snapshot. Numbers are assigned to windows when you open it. If you close or add a window, reopen the list to refresh. Never assume a project keeps the same key.

## What to expect

- Standard local VS Code windows only. Titles come from the macOS window list. A custom title format can change the labels. Similar titles may be hard to distinguish.
- The panel takes keyboard focus while visible. A key typed during hover can go to the panel. Disable “Open at top edge” for click-only use. There is no global keyboard listener or scroll interception.
- Other Spaces, full-screen windows, minimization, multiple displays and competing notch utilities need real-world testing. “Check window” means Perch could not confirm the intended window was frontmost.
- The preview does not read terminal content, modify editor settings, install hooks, approve requests or make network calls. It keeps window data in memory and saves the hover preference locally.
- Tested on the build Mac with model checks, a native panel smoke test and simulated input. Live focus across an actual VS Code session is not verified. This is a preview, not a production release.

## Build locally

Use a Mac with a Swift toolchain and macOS SDK. The build was prepared with Swift 6.2.3. No package manager or external runtime dependencies are required.

```sh
git clone https://github.com/universethec/perch.git
cd perch
bash tools/build.sh
open build/Perch.app
```

The build script runs the model tests and creates an ad hoc signed app for the build Mac's architecture. To run the separate graphical smoke test from an interactive Mac desktop, compile with the test flag.

```sh
swiftc -D PERCH_SMOKE -module-cache-path build/cache Sources/*.swift -o build/smoke
build/smoke
```

The smoke test displays sample rows, saves a local panel image and sends a test digit directly to its own panel. The optional motion graphic can be regenerated with `bash tools/motion.sh` and FFmpeg.

## Remove

Quit Perch from the Perch menu, remove the app and revoke its Accessibility access. No background service or login item is installed.

## License

Free for individual, non-commercial use under the [Perch Personal Use License](LICENSE). Share the link to this repository. Commercial use and redistribution require permission.
